# Phase 7: Summary aggregation service.
#
# Single-row roll-up for the authorized content set within the validated
# period. All distinct counts are pre-aggregated to avoid Cartesian
# multiplication when joining views/likes/comments.
#
# Returns a plain Hash (no AR objects) so callers can render JSON directly.
module Analytics
  class Summary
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

      # Pre-aggregate each metric independently
      views_agg      = views_aggregation
      viewers_agg    = unique_viewers_aggregation
      likes_agg      = likes_aggregation
      comments_agg   = comments_aggregation
      replies_agg    = replies_aggregation

      views       = views_agg[:count]
      unique_viewers = viewers_agg[:count]
      likes       = likes_agg[:count]
      comments    = comments_agg[:count]
      replies     = replies_agg[:count]

      # Engagement actions per 100 views = (likes + comments + replies) / views * 100.
      # The compatibility field name is `engagement_rate`; clients must present
      # it as actions per 100 views rather than as a conventional percentage.
      # Returns 0.0 with a flag when views == 0 to avoid NaN/Infinity.
      if views.positive?
        engagement_rate = ((likes + comments + replies).to_f / views * 100).round(2)
        denominator_zero = false
      else
        engagement_rate = 0.0
        denominator_zero = true
      end

      {
        views: views,
        unique_viewers: unique_viewers,
        likes: likes,
        comments: comments,
        replies: replies,
        engagement_rate: engagement_rate,
        engagement_denominator_zero: denominator_zero,
        content_count: content_count,
        period: @period.metadata.merge(scope: @scope.scope_label)
      }
    end

    private

    def empty_result
      {
        views: 0,
        unique_viewers: 0,
        likes: 0,
        comments: 0,
        replies: 0,
        engagement_rate: 0.0,
        engagement_denominator_zero: true,
        content_count: 0,
        period: @period.metadata.merge(scope: @scope.scope_label)
      }
    end

    def content_count
      @scope.articles.count + @scope.reviews.count + @scope.wines.count
    end

    # Builds ONE relation with the three role-scoped content branches OR'ed
    # together, so each metric is a single query instead of one per content
    # type:
    #   (viewable_type = 'Article' AND viewable_id IN (SELECT id FROM articles ...))
    #   OR (viewable_type = 'Review' AND viewable_id IN (SELECT id FROM reviews ...))
    #   OR (viewable_type = 'Wine' AND viewable_id IN (SELECT id FROM wines ...))
    # The branches are disjoint by content type, so a combined COUNT equals
    # the previous sum of per-type counts. There are no `ids.empty?` probes:
    # an empty id subquery simply matches no rows.
    def combined_across_content_types(&block)
      [
        block.call("Article", @scope.articles.select(:id)),
        block.call("Review",  @scope.reviews.select(:id)),
        block.call("Wine",    @scope.wines.select(:id))
      ].reduce { |combined, relation| combined.or(relation) }
    end

    def events_in_window
      combined_across_content_types do |type, ids|
        Analytics::Event.accepted
          .where(viewable_type: type, viewable_id: ids)
          .in_window(@period.start_at, @period.end_at)
      end
    end

    # Views aggregation — total accepted events in window.
    def views_aggregation
      { count: events_in_window.count }
    end

    # Unique viewers — distinct identities (account:X + visitor:Y) in window,
    # counted per content type and summed (a viewer who saw both an Article
    # and a Wine counts once for each type — unchanged semantics). The group
    # by content type keeps that definition while still running one query.
    def unique_viewers_aggregation
      { count: events_in_window.group(:viewable_type).distinct.count(:identity).values.sum }
    end

    # Likes — count of Like rows on authorized content, created within the window.
    # Note: Like.created_at is used (not analytics_events.viewed_at) because
    # likes are explicit actions with their own timestamp.
    def likes_aggregation
      { count: combined_across_content_types { |type, ids|
        Like.where(likeable_type: type, likeable_id: ids)
          .where(created_at: @period.start_at...@period.end_at)
      }.count }
    end

    # Comments — visible (not soft-deleted) top-level comments on authorized content.
    def comments_aggregation
      { count: combined_across_content_types { |type, ids|
        Comment.visible
          .top_level
          .where(commentable_type: type, commentable_id: ids)
          .where(created_at: @period.start_at...@period.end_at)
      }.count }
    end

    # Replies — visible child comments on authorized content.
    def replies_aggregation
      { count: combined_across_content_types { |type, ids|
        Comment.visible
          .where.not(parent_id: nil)
          .where(commentable_type: type, commentable_id: ids)
          .where(created_at: @period.start_at...@period.end_at)
      }.count }
    end
  end
end
