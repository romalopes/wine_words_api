# Phase 7: Top content aggregation service.
#
# Ranks authorized content by views (default) or engagement within the
# validated period. Supports pagination, deterministic sorting, and
# include-zero-views content when requested.
#
# Returns { rows: [...], total: Integer, period: {...} }
module Analytics
  class TopContent
    SORTS = %w[views unique_viewers likes comments engagement_rate published_at].freeze
    DIRECTIONS = %w[asc desc].freeze

    def self.call(scope, period, params)
      new(scope, period, params).call
    end

    def initialize(scope, period, params)
      @scope = scope
      @period = period
      @params = params
    end

    def call
      return empty_result if @period.empty?

      sort    = SORTS.include?(@params[:sort].to_s) ? @params[:sort].to_s : "views"
      dir     = DIRECTIONS.include?(@params[:direction].to_s) ? @params[:direction].to_s : "desc"
      page    = [ @params[:page].to_i, 1 ].max
      per_page = [ @params[:per_page].to_i, 1 ].max.clamp(1, 100)
      # Query-string params arrive as strings: "false" is present? in Ruby,
      # so a plain present? check treated include_zero_views=false as true and
      # the dashboard's "Include items with zero views" unchecked state had no
      # effect. Cast instead: true/"true" → include, false/"false"/absent → skip.
      include_zero = ActiveModel::Type::Boolean.new.cast(@params[:include_zero_views]) ? true : false

      # Load all authorized content with pre-aggregated metrics
      all_content = load_all_content(include_zero)

      # Apply sorting
      sorted = sort_content(all_content, sort, dir)

      # Pagination
      total = sorted.size
      offset = (page - 1) * per_page
      rows = sorted[offset, per_page] || []

      {
        rows: rows,
        total: total,
        page: page,
        per_page: per_page,
        sort: sort,
        direction: dir,
        period: @period.metadata.merge(scope: @scope.scope_label)
      }
    end

    private

    def empty_result
      {
        rows: [],
        total: 0,
        page: 1,
        per_page: 20,
        sort: "views",
        direction: "desc",
        period: @period.metadata.merge(scope: @scope.scope_label)
      }
    end

    # Row projections: only the columns the response returns. Loading full
    # records pulled every published article's HTML `body` and review's
    # `comment` — large text blobs this endpoint never returns — into memory
    # for the whole tables (1000-row batches), which spiked memory badly
    # enough to OOM the web instance while the dashboard's summary /
    # timeseries requests ran concurrently.
    ARTICLE_COLUMNS = %i[id title published_at user_id].freeze
    REVIEW_COLUMNS  = %i[id title published_at user_id].freeze
    WINE_COLUMNS    = %i[id name created_at].freeze

    def load_all_content(include_zero)
      # Narrow projections only: each row holds five tiny columns (no `body`
      # / `comment` HTML blobs), ordered by id like the previous find_each so
      # row input order — and therefore tie ordering in sort_content — stays
      # identical.
      articles = @scope.articles.select(*ARTICLE_COLUMNS).order(:id).to_a
      reviews  = @scope.reviews.select(*REVIEW_COLUMNS).order(:id).to_a
      wines    = @scope.wines.select(*WINE_COLUMNS).order(:id).to_a

      metrics = aggregate_content_metrics
      authors = author_names(articles.map(&:user_id) + reviews.map(&:user_id))

      build_rows(articles, "Article", "article", metrics, include_zero) { |a| [ a.title, a.published_at&.iso8601, authors[a.user_id] ] } +
        build_rows(reviews, "Review", "review", metrics, include_zero) { |r| [ r.title, r.published_at&.iso8601, authors[r.user_id] ] } +
        build_rows(wines, "Wine", "wine", metrics, include_zero) { |w| [ w.name, w.created_at&.iso8601, nil ] }
    end

    def build_rows(records, type, content_type, metrics, include_zero)
      records.filter_map do |record|
        m = metrics[[ type, record.id ]] || zero_metrics
        next if m[:views].zero? && !include_zero

        title, published_at, author_name = yield(record)
        m.merge(
          content_id: record.id,
          content_type: content_type,
          title: title,
          published_at: published_at,
          author_name: author_name,
        )
      end
    end

    # One query for the page of authors instead of one `user` load per row.
    def author_names(user_ids)
      ids = user_ids.compact.uniq
      return {} if ids.empty?

      User.where(id: ids).includes(:account).to_h { |user| [ user.id, user.display_name ] }
    end

    # All three content types in five grouped queries (one per metric). Each
    # branch semi-joins the role-scoped id subquery, e.g.
    #   (viewable_type = 'Article' AND viewable_id IN (SELECT id FROM articles ...))
    #   OR (viewable_type = 'Review' AND ...)
    #   OR (viewable_type = 'Wine' AND ...)
    # The branches are disjoint by content type and the [type, id] group key
    # keeps every per-item value identical to the previous per-type queries.
    # There are no `ids.empty?` probes: an empty id subquery matches no rows.
    def combined_across_content_types(&block)
      [
        block.call("Article", @scope.articles.select(:id)),
        block.call("Review",  @scope.reviews.select(:id)),
        block.call("Wine",    @scope.wines.select(:id))
      ].reduce { |combined, relation| combined.or(relation) }
    end

    def aggregate_content_metrics
      events = combined_across_content_types do |type, ids|
        Analytics::Event.accepted
          .where(viewable_type: type, viewable_id: ids)
          .in_window(@period.start_at, @period.end_at)
      end
      likes = combined_across_content_types do |type, ids|
        Like.where(likeable_type: type, likeable_id: ids)
          .where(created_at: @period.start_at...@period.end_at)
      end
      comments = combined_across_content_types do |type, ids|
        Comment.visible.top_level
          .where(commentable_type: type, commentable_id: ids)
          .where(created_at: @period.start_at...@period.end_at)
      end
      replies = combined_across_content_types do |type, ids|
        Comment.visible.where.not(parent_id: nil)
          .where(commentable_type: type, commentable_id: ids)
          .where(created_at: @period.start_at...@period.end_at)
      end

      views = events.group(:viewable_type, :viewable_id).count
      unique_viewers = events.group(:viewable_type, :viewable_id).distinct.count(:identity)
      like_counts = likes.group(:likeable_type, :likeable_id).count
      comment_counts = comments.group(:commentable_type, :commentable_id).count
      reply_counts = replies.group(:commentable_type, :commentable_id).count

      keys = (views.keys + unique_viewers.keys + like_counts.keys + comment_counts.keys + reply_counts.keys).uniq
      keys.to_h do |key|
        views_count = views[key] || 0
        like_count = like_counts[key] || 0
        comment_count = comment_counts[key] || 0
        reply_count = reply_counts[key] || 0
        [ key, {
          views: views_count,
          unique_viewers: unique_viewers[key] || 0,
          likes: like_count,
          comments: comment_count,
          replies: reply_count,
          # Compatibility field name: this is engagement actions per 100 views,
          # not a conventional percentage rate.
          engagement_rate: views_count.positive? ? ((like_count + comment_count + reply_count).to_f / views_count * 100).round(2) : 0.0
        } ]
      end
    end

    def zero_metrics
      { views: 0, unique_viewers: 0, likes: 0, comments: 0, replies: 0, engagement_rate: 0.0 }
    end

    def sort_content(items, sort, dir)
      items.sort_by do |item|
        val = item[sort.to_sym] || 0
        dir == "asc" ? val : -val
      end
    end
  end
end
