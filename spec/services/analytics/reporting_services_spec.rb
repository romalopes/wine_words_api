require "rails_helper"

# Regression coverage for the reporting services (Summary / TopContent /
# Timeseries).
#
# They were rewritten to run one query per metric instead of one per content
# type (plus a per-branch EXISTS probe), and TopContent now projects only the
# columns it returns instead of loading full Article/Review records. These
# specs pin both the numbers (counting semantics must not change) and query
# budgets so per-type loops cannot creep back in.
RSpec.describe "Analytics reporting services" do # rubocop:disable RSpec/DescribeClass -- covers multiple analytics service classes
  let(:admin) do
    user = User.create!(first_name: "Analytics Admin",
                        email: "analytics-admin-#{SecureRandom.hex(4)}@example.com",
                        password: "password123")
    user.roles << Role.find_or_create_by!(name: "Admin")
    user
  end
  let(:producer) { Producer.create!(name: "Reporting Producer #{SecureRandom.hex(3)}") }
  let(:published_at) { Time.current.change(usec: 0) - 5.days }
  let(:article) do
    Article.create!(title: "Reporting Article One", user: admin, status: "published", published_at: published_at)
  end
  let(:article_two) do
    Article.create!(title: "Reporting Article Two", user: admin, status: "published", published_at: published_at)
  end
  let(:wine) { Wine.create!(name: "Reporting Wine One", producer: producer, color: "Red") }
  let(:wine_two) { Wine.create!(name: "Reporting Wine Two", producer: producer, color: "Red") }
  let(:vintage) { Vintage.create!(wine: wine, year: 2020) }
  let(:review) do
    Review.create!(title: "Reporting Review One", score: 90, status: "published",
                   user: admin, vintage: vintage, published_at: published_at)
  end
  let(:scope) { Analytics::Scope.new(admin) }

  # Ten days ago, truncated to the second so the dedup unique index
  # (viewable_type, viewable_id, identity, viewed_at) never collides.
  let(:base) { (Time.current - 10.days).utc.change(usec: 0) }

  def visitor(n) = format("visitor:aaaaaaaa-0000-4000-8000-%012d", n)

  def resolve_period(raw, history_from: nil)
    period, error = Analytics::Period.resolve(
      raw,
      max_range_days: Rails.application.config.analytics[:max_custom_range_days],
      history_from: history_from || Analytics::Event.accepted.minimum(:viewed_at)
    )
    raise "period error: #{error}" if error
    period
  end

  # Deterministic activity for the admin scope:
  #   Article one : 4 views (u1 twice, u2 twice — one of u2's inside 7d), 1 like, 1 top comment, 1 reply
  #   Article two : 1 view (u1), 1 like
  #   Review one  : 2 views (u1, u3), 1 like, 1 top comment
  #   Wine one    : 1 view (u1), 1 like, 1 top comment
  #   Wine two    : 1 view (u4)
  #   + a rejected event (u5) and a 45-day-old event (u6) that must not count
  #   + a soft-deleted comment that must not count
  def seed_activity!
    [
      [ "Article", article.id, visitor(1), base ],
      [ "Article", article.id, visitor(1), base + 1.hour ],
      [ "Article", article.id, visitor(2), base + 2.hours ],
      [ "Article", article.id, visitor(2), Time.current - 2.days ],
      [ "Article", article_two.id, visitor(1), base + 3.hours ],
      [ "Review", review.id, visitor(1), base + 4.hours ],
      [ "Review", review.id, visitor(3), base + 5.hours ],
      [ "Wine", wine.id, visitor(1), base + 6.hours ],
      [ "Wine", wine_two.id, visitor(4), base + 7.hours ],
      [ "Article", article.id, visitor(5), base + 8.hours, false ],
      [ "Article", article.id, visitor(6), Time.current - 45.days ]
    ].each do |type, id, identity, at, accepted = true|
      Analytics::Event.create!(viewable_type: type, viewable_id: id, identity: identity,
                               viewed_at: at, accepted: accepted, source: "web")
    end

    Like.create!(user: admin, likeable: article, created_at: base + 9.hours)
    Like.create!(user: admin, likeable: article_two, created_at: base + 10.hours)
    Like.create!(user: admin, likeable: review, created_at: base + 11.hours)
    Like.create!(user: admin, likeable: wine, created_at: base + 12.hours)

    top = Comment.create!(user: admin, commentable: article, body: "top", created_at: base + 13.hours)
    Comment.create!(user: admin, commentable: article, parent: top, body: "reply", created_at: base + 14.hours)
    Comment.create!(user: admin, commentable: review, body: "top r", created_at: base + 15.hours)
    Comment.create!(user: admin, commentable: wine, body: "top w", created_at: base + 16.hours)
    Comment.create!(user: admin, commentable: article, body: "deleted",
                    created_at: base + 17.hours, deleted_at: base + 18.hours)
  end

  describe Analytics::Summary do
    include ActiveSupport::Testing::TimeHelpers

    before { seed_activity! }

    it "aggregates totals for the authorized content set in the window" do
      result = described_class.call(scope, resolve_period({ "period" => "30d" }), {})

      expect(result[:views]).to eq(9)
      # Unique viewers keep their per-content-type definition and are summed:
      # u1 viewed an article, a review and a wine, so it counts in each of
      # the three type totals (2 + 2 + 2), not once overall (4).
      expect(result[:unique_viewers]).to eq(6)
      expect(result[:likes]).to eq(4)
      expect(result[:comments]).to eq(3)
      expect(result[:replies]).to eq(1)
      expect(result[:engagement_rate]).to eq(88.89)
      expect(result[:engagement_denominator_zero]).to be(false)
      expect(result[:content_count]).to eq(5)
    end

    it "excludes rejected events, out-of-window events and deleted comments" do
      result = described_class.call(scope, resolve_period({ "period" => "30d" }), {})

      # 9 accepted in-window events exist (11 seeded: 1 rejected, 1 45 days
      # old); the soft-deleted comment is not counted in comments (3).
      expect(result[:views]).to eq(9)
      expect(result[:comments]).to eq(3)
    end

    it "limits totals to the requested period token" do
      result = described_class.call(scope, resolve_period({ "period" => "7d" }), {})

      expect(result[:views]).to eq(1)
      expect(result[:unique_viewers]).to eq(1)
    end

    it "supports custom historical date ranges" do
      now = Time.current
      period = resolve_period({
        "start_date" => (now - 12.days).utc.to_date.iso8601,
        "end_date" => (now - 9.days).utc.to_date.iso8601
      })

      result = described_class.call(scope, period, {})

      # Everything except the view from 2 days ago falls inside the range.
      expect(result[:views]).to eq(8)
      expect(result[:unique_viewers]).to eq(6)
      expect(result[:likes]).to eq(4)
    end

    it "returns a zero-denominator flag when the window has no views" do
      travel_to(Time.current + 400.days) do
        result = described_class.call(scope, resolve_period({ "period" => "30d" }), {})

        expect(result[:views]).to eq(0)
        expect(result[:engagement_rate]).to eq(0.0)
        expect(result[:engagement_denominator_zero]).to be(true)
      end
    end
  end


  describe Analytics::TopContent do
    let(:zero_view_article) do
      Article.create!(title: "Reporting Zero Article", user: admin, status: "published")
    end
    let(:params) do
      { sort: "views", direction: "desc", page: 1, per_page: 20, include_zero_views: "true" }
    end

    before do
      seed_activity!
      zero_view_article
    end


    it "ranks content by views and exposes per-item metrics" do
      result = described_class.call(scope, resolve_period({ "period" => "30d" }), params)

      expect(result[:total]).to eq(6)
      top = result[:rows].first
      expect(top).to include(
        content_type: "article", content_id: article.id, title: "Reporting Article One",
        views: 4, unique_viewers: 2, likes: 1, comments: 1, replies: 1, engagement_rate: 75.0
      )
      expect(top[:author_name]).to eq(admin.display_name)
      expect(top[:published_at]).to be_present

      by_key = result[:rows].index_by { |r| [ r[:content_type], r[:content_id] ] }
      expect(by_key[[ "review", review.id ]]).to include(
        views: 2, unique_viewers: 2, likes: 1, comments: 1, replies: 0, engagement_rate: 100.0
      )
      expect(by_key[[ "wine", wine.id ]]).to include(
        views: 1, unique_viewers: 1, likes: 1, comments: 1, replies: 0, engagement_rate: 200.0, author_name: nil
      )
      expect(result[:rows].map { |r| r[:views] }).to eq(result[:rows].map { |r| r[:views] }.sort.reverse)
    end

    it "includes zero-view content only when include_zero_views is present" do
      with_zero = described_class.call(scope, resolve_period({ "period" => "30d" }), params)
      zero_row = with_zero[:rows].find { |r| [ r[:content_type], r[:content_id] ] == [ "article", zero_view_article.id ] }
      expect(zero_row).to include(views: 0, unique_viewers: 0, likes: 0, comments: 0, replies: 0, engagement_rate: 0.0)

      without_zero = described_class.call(scope, resolve_period({ "period" => "30d" }), params.merge(include_zero_views: nil))
      expect(without_zero[:total]).to eq(5)
      expect(without_zero[:rows].map { |r| r[:content_id] }).not_to include(zero_view_article.id)
    end

    it "treats the query-string value include_zero_views=false like omitting it" do
      result = described_class.call(scope, resolve_period({ "period" => "30d" }),
                                    params.merge(include_zero_views: "false"))

      expect(result[:total]).to eq(5)
      expect(result[:rows].map { |r| r[:content_id] }).not_to include(zero_view_article.id)
    end

    it "paginates deterministically and reports the unpaginated total" do
      period = resolve_period({ "period" => "30d" })
      page_one = described_class.call(scope, period, params.merge(per_page: 3, page: 1))
      page_two = described_class.call(scope, period, params.merge(per_page: 3, page: 2))
      page_three = described_class.call(scope, period, params.merge(per_page: 3, page: 3))

      expect(page_one[:total]).to eq(6)
      expect(page_one[:page]).to eq(1)
      expect(page_one[:per_page]).to eq(3)
      expect(page_one[:rows].size).to eq(3)
      expect(page_two[:rows].size).to eq(3)
      expect(page_three[:rows]).to be_empty

      keys_one = page_one[:rows].map { |r| [ r[:content_type], r[:content_id] ] }
      keys_two = page_two[:rows].map { |r| [ r[:content_type], r[:content_id] ] }
      expect(keys_one & keys_two).to be_empty
      expect((keys_one + keys_two).uniq.size).to eq(6)
    end


    it "sorts by engagement rate in both directions" do
      period = resolve_period({ "period" => "30d" })
      ascending = described_class.call(scope, period, params.merge(sort: "engagement_rate", direction: "asc"))
      descending = described_class.call(scope, period, params.merge(sort: "engagement_rate", direction: "desc"))

      expect(ascending[:rows].last).to include(content_type: "wine", content_id: wine.id, engagement_rate: 200.0)
      expect(descending[:rows].first).to include(content_type: "wine", content_id: wine.id, engagement_rate: 200.0)
      expect(ascending[:rows].first[:engagement_rate]).to eq(0.0)
      expect(descending[:rows].last[:engagement_rate]).to eq(0.0)
      expect(ascending[:rows].map { |r| r[:engagement_rate] })
        .to eq(ascending[:rows].map { |r| r[:engagement_rate] }.sort)
    end

    it "restricts non-admin scopes to owned content plus wines" do
      reviewer = User.create!(first_name: "Reporting Reviewer",
                              email: "reporting-reviewer-#{SecureRandom.hex(4)}@example.com",
                              password: "password123")
      reviewer.roles << Role.find_or_create_by!(name: "Reviewer")
      own_article = Article.create!(title: "Reviewer Own Article", user: reviewer, status: "published")
      Analytics::Event.create!(viewable_type: "Article", viewable_id: own_article.id, identity: visitor(7),
                               viewed_at: base, accepted: true, source: "web")

      result = described_class.call(Analytics::Scope.new(reviewer), resolve_period({ "period" => "30d" }), params)

      keys = result[:rows].map { |r| [ r[:content_type], r[:content_id] ] }
      expect(keys).to include([ "article", own_article.id ], [ "wine", wine.id ], [ "wine", wine_two.id ])
      expect(keys).not_to include([ "article", article.id ], [ "article", article_two.id ], [ "review", review.id ])
      expect(result[:total]).to eq(3)
    end
  end

  describe Analytics::Timeseries do
    it "buckets accepted views by day with per-bucket unique viewers" do
      # Resolve with an explicit history start: no events exist yet in this
      # example, and without history the resolved period would be "empty".
      period = resolve_period({ "period" => "30d" }, history_from: 60.days.ago)
      start_at = period.start_at
      # Bucket index 2 covers [start_at + 2 days, start_at + 3 days).
      bucket_two = start_at + 2.days + 12.hours
      Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id, identity: visitor(1),
                               viewed_at: bucket_two, accepted: true, source: "web")
      Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id, identity: visitor(2),
                               viewed_at: bucket_two + 1.hour, accepted: true, source: "web")
      Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id, identity: visitor(1),
                               viewed_at: start_at + 5.days + 1.hour, accepted: true, source: "web")
      Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id, identity: visitor(3),
                               viewed_at: bucket_two, accepted: false, source: "web")

      result = described_class.call(scope, period, { grouping: "day" })

      expect(result[:buckets].size).to be_between(29, 30)
      expect(result[:total_views]).to eq(3)
      expect(result[:buckets].sum { |b| b[:views] }).to eq(3)
      expect(result[:buckets][2]).to include(views: 2, unique_viewers: 2)
      expect(result[:buckets][5]).to include(views: 1, unique_viewers: 1)
      expect(result[:buckets].reject { |b| b[:views].zero? }.size).to eq(2)
    end

    it "aggregates into weekly buckets when grouping=week" do
      period = resolve_period({ "period" => "30d" }, history_from: 60.days.ago)
      start_at = period.start_at
      Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id, identity: visitor(1),
                               viewed_at: start_at + 1.day + 1.hour, accepted: true, source: "web")
      Analytics::Event.create!(viewable_type: "Article", viewable_id: article.id, identity: visitor(2),
                               viewed_at: start_at + 9.days + 1.hour, accepted: true, source: "web")

      result = described_class.call(scope, period, { grouping: "week" })

      expect(result[:grouping]).to eq("week")
      expect(result[:buckets].size).to eq(5)
      expect(result[:buckets][0][:views]).to eq(1)
      expect(result[:buckets][1][:views]).to eq(1)
      expect(result[:total_views]).to eq(2)
    end
  end


  describe "query budgets (regression guard)" do
    before { seed_activity! }

    def count_sql
      count = 0
      callback = ->(*args) do
        payload = args.last
        count += 1 unless payload[:name] == "SCHEMA" || payload[:cached]
      end
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
      count
    end

    it "runs one query per metric instead of one per content type" do
      period = resolve_period({ "period" => "30d" })

      summary_queries = count_sql { Analytics::Summary.call(scope, period, {}) }
      top_content_queries = count_sql { Analytics::TopContent.call(scope, period, { include_zero_views: "true" }) }
      timeseries_queries = count_sql { Analytics::Timeseries.call(scope, period, { grouping: "day" }) }

      # Pre-optimization counts were 34 / 28 / 6 (per-type loops plus one
      # EXISTS probe per content type per metric, and a full id pluck in
      # TopContent). These ceilings fail if those loops come back.
      expect(summary_queries).to be <= 10
      expect(top_content_queries).to be <= 12
      expect(timeseries_queries).to be <= 4
    end
  end
end
