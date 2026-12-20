# Full-detail serializer used by Api::V1::ReviewsController#show / #create /
# #update / #my_reviews. Ships everything the review detail and edit UIs
# render: comment, drink window, wine/vintage context, categories and images.
class ReviewSerializer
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
      comment: @review.comment,
      score: @review.score&.to_f,
      status: @review.status,
      drink_from: @review.drink_from,
      drink_to: @review.drink_to,
      drink_plus: @review.drink_plus,
      user_id: @review.user_id,
      reviewer_name: @review.user&.display_name || @review.user&.email || "Unknown",
      vintage_id: @review.vintage_id,
      vintage_year: @review.vintage&.year,
      vintage_no_vintage: @review.vintage&.no_vintage,
      wine_name: wine&.name,
      wine_slug: wine&.slug,
      producer_id: wine&.producer_id,
      category: @review.categories.map(&:name).join(", ").presence,
      categories: categories,
      category_ids: @review.categories.map(&:id),
      source: @review.source,
      # Issue #185: draft-only deadline/overdue state, mirroring WinePackage.
      deadline: @review.deadline&.iso8601,
      overdue: @review.overdue?,
      days_until_deadline: @review.days_until_deadline,
      images: image_urls(@review),
      image_ids: image_ids(@review),
      image_details: image_details(@review),
      primary_image: primary_image(@review) || wine_primary_image,
      # Wine fallback: when the review itself has no images, the UI shows
      # the reviewed wine's image instead (same as the list serializer's
      # `wine_image`, but merged here so `primary_image` just works).
      wine_image: wine_primary_image,
      published_at: @review.published_at&.iso8601,
      created_at: @review.created_at&.iso8601,
      updated_at: @review.updated_at&.iso8601,
      **like_fields(@review, @liked_ids)
    }
  end

  private

  def categories
    @review.categories.map { |c| { id: c.id, name: c.name, slug: c.slug } }
  end

  # The reviewed wine (vintage -> wine). Memoised so the payload's
  # `wine_name` / `wine_slug` / `producer_id` and the image fallback share one
  # lookup.
  def wine
    return @wine if defined?(@wine)

    @wine = @review.vintage&.wine
  end

  # Primary image of the reviewed wine (vintage -> wine), or nil.
  # Used as fallback when the review itself carries no images.
  # Falls back further to the wine's own `wine_image`/primary chain so the
  # full-size original is used rather than a cropped variant.
  #
  # Memoised: `as_json` needs it twice (`primary_image` fallback and
  # `wine_image`). Without the memo each call runs `wine.images.any?` — an
  # EXISTS query when the association isn't preloaded — which duplicated a
  # query per card in the related-reviews footer (visible in production logs).
  def wine_primary_image
    return @wine_primary_image if defined?(@wine_primary_image)

    @wine_primary_image =
      if wine&.images&.any?
        images = ordered_images(wine)
        primary = images.find(&:primary?) || images.first
        primary&.file&.attached? ? blob_url(primary.file.blob) : nil
      end
  end
end
