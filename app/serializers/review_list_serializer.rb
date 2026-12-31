# Lean serializer used by Api::V1::ReviewsController#index (list views) only.
# Ships the fields the list/table cards render, avoiding full-detail-only
# payload such as per-image details and the drink window.
class ReviewListSerializer
  include ImageAttributes
  include LikeAttributes

  def initialize(review, base_url = nil, liked_ids: nil)
    @review = review
    @base_url = base_url
    @liked_ids = liked_ids
  end

  def as_json
    {
      id: @review.id,
      slug: @review.slug,
      title: @review.title,
      comment: @review.comment&.slice(0, 50),
      score: @review.score&.to_f,
      status: @review.status,
      source: @review.source,
      reviewer_name: @review.user&.display_name || @review.user&.email || "Unknown",
      wine_name: wine&.name,
      wine_slug: wine&.slug,
      producer_id: wine&.producer_id,
      vintage_year: @review.vintage&.year,
      vintage_no_vintage: @review.vintage&.no_vintage,
      category: @review.categories.map(&:name).join(", ").presence,
      categories: @review.categories.map { |c| { id: c.id, name: c.name, slug: c.slug } },
      grapes: wine&.grapes&.map { |g| { id: g.id, name: g.name, slug: g.slug } } || [],
      regions: wine&.regions&.map { |r| { id: r.id, name: r.name, slug: r.slug } } || [],
      published_at: @review.published_at&.iso8601,
      deadline: @review.deadline&.iso8601,
      overdue: @review.overdue?,
      days_until_deadline: @review.days_until_deadline,
      created_at: @review.created_at&.iso8601,
      updated_at: @review.updated_at&.iso8601,
      **like_fields(@review, @liked_ids),
      images: image_urls(@review),
      wine_image: wine_image_url
    }
  end

  private

  # The reviewed wine (vintage -> wine). Memoised (mirrors ReviewSerializer):
  # `as_json` reads it five times (name, slug, producer_id, grapes, regions)
  # and `wine_image_url` a sixth — without the memo each read re-walked the
  # vintage association for every card in the listing (issue #220).
  def wine
    return @wine if defined?(@wine)

    @wine = @review.vintage&.wine
  end

  def wine_image_url
    return nil unless wine&.images&.any?

    images = ordered_images(wine)
    primary = images.find(&:primary?) || images.first
    primary&.file&.attached? ? blob_url(primary.file.blob) : nil
  end
end
