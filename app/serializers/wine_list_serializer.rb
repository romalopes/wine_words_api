# Lean serializer used by Api::V1::WinesController#index (list views) only.
# It ships only the fields the list/card/table UIs render, plus a single
# pre-computed vintage count, avoiding the full detail payload (vintages,
# taste parameters, region countries, image blobs) that dominates response
# size and slows the "All Wines" page as the wine library grows.
#
# `include_parameters: false` drops the taste-parameter block (the `parameters`
# key is then absent, not empty). The grouped "N wines per category" view
# renders cards that never show taste parameters, and `parameters` costs one
# query per wine (wine_taste_parameters) plus one per taste parameter, so that
# action opts out instead of preloading data it throws away.
class WineListSerializer
  include ImageAttributes
  include LikeAttributes

  def initialize(wine, base_url = nil, vintage_counts = {}, liked_ids: nil, user: nil,
                 include_parameters: true)
    @wine = wine
    @base_url = base_url
    @vintage_counts = vintage_counts
    @liked_ids = liked_ids
    @user = user
    @include_parameters = include_parameters
  end

  def as_json
    {
      id: @wine.id,
      slug: @wine.slug,
      name: @wine.name,
      color: @wine.color,
      sparkling: @wine.sparkling,
      category: @wine.categories.map(&:name).join(", ").presence,
      producer: producer,
      grapes: grapes,
      regions: regions,
      **parameters_field,
      vintages_count: @vintage_counts[@wine.id] || 0,
      **like_fields(@wine, @liked_ids),
      images: image_urls(@wine)
    }
  end

  private

  # `**{}` when the caller opted out keeps the key order of the payload intact
  # for the callers that still serialize taste parameters.
  def parameters_field
    return {} unless @include_parameters

    { parameters: parameters }
  end

  def producer
    return nil unless @wine.producer

    {
      id: @wine.producer.id,
      slug: @wine.producer.slug,
      name: @wine.producer.name
    }
  end

  def grapes
    @wine.grapes.map { |grape| { id: grape.id, slug: grape.slug, name: grape.name } }
  end

  def regions
    @wine.regions.map { |region| { id: region.id, slug: region.slug, name: region.name } }
  end

  def parameters
    # `user_linked?` runs up to three EXISTS queries for a signed-in
    # non-manager, and its answer is the same for every parameter of this
    # wine, so it is resolved once per card instead of once per parameter.
    linked = @wine.user_linked?(@user)
    @wine.wine_taste_parameters.map do |wtp|
      {
        id: wtp.id,
        taste_parameter_id: wtp.taste_parameter_id,
        taste_parameter_slug: wtp.taste_parameter.slug,
        # Only include score if user is linked to the wine (admin/editor/reviewer, reviewer, producer member)
        score: linked ? wtp.score : nil
      }
    end
  end
end
