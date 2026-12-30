class Api::V1::WinesController < ApplicationController
  include Pundit::Authorization
  audit_actions :create, :update, :destroy

  # The columns WineListSerializer actually reads. Selecting them explicitly
  # keeps `wines.prompt` (a text column holding the LLM prompt) and the other
  # unused columns out of every list response and out of Ruby memory — the
  # grouped/index/advanced_search payloads all render the same lean card.
  LIST_SELECT = [
    "wines.id", "wines.slug", "wines.name", "wines.color",
    "wines.sparkling", "wines.likes_count", "wines.producer_id"
  ].join(", ").freeze

  def log_description
    "#{audit_verb} wine \"#{@wine.name}\""
  end

  def log_objects
    [ @wine, @wine&.producer ].compact
  end


  # Wine management (create/update/destroy) is restricted to signed-in Admins,
  # Editors and Reviewers (= User#wine_manager?); reading stays public.
  before_action :authenticate_user!, only: [ :create, :update, :destroy ]
  skip_before_action :authenticate_user!, only: [ :index, :show, :search, :advanced_search ]

  def index
    wines = Wine.select(LIST_SELECT)
                .eager_load(:producer)
                .preload(:grapes, :regions, :categories,
                         wine_taste_parameters: :taste_parameter,
                         images: { file_attachment: :blob })
                .order(:name)
    wines = wines.where(producer_id: params[:producer_id]) if params[:producer_id].present?
    wines = wines.joins(:grapes).where(grapes: { id: params[:grape_id] }) if params[:grape_id].present?
    wines = wines.joins(:wine_categories).where(wine_categories: { category_id: params[:category_id] }) if params[:category_id].present?
    wines = wines.left_outer_joins(:wine_categories).where(wine_categories: { id: nil }) if params[:uncategorised] == "true"
    wines = wines.joins(:producer).where(producers: { country_id: params[:country_id] }) if params[:country_id].present?
    wines = wines.joins(:wine_regions).where(wine_regions: { region_id: params[:region_id] }) if params[:region_id].present?

    # Vintage counts come from a single grouped query instead of one query
    # per vintage (the old N+1 that dominated the "All Wines" response time).
    return if render_paginated(wines) { |items| serialize_wines(items) }

    render json: serialize_wines(wines)
  end

  def serialize_wines(wines, vintage_counts = nil)
    wines = wines.to_a
    vintage_counts ||= Vintage.where(wine_id: wines.map(&:id)).group(:wine_id).count
    liked_ids = Likes.liked_ids_for(wines, current_user)
    wines.map { |wine| WineListSerializer.new(wine, request.base_url, vintage_counts, liked_ids: liked_ids, user: current_user).as_json }
  end

  # GET /api/v1/wines/grouped?per_group=12
  # Server-side "12 wines per category" view for the All Wines page. Returns
  # up to `per_group` wines per category plus each category's total count,
  # so the response size stays ~12 × #categories regardless of how many
  # thousands of wines exist. Uncategorised (wine_categories.id IS NULL) is
  # grouped under "Uncategorised" and always appears last; category display
  # order mirrors the frontend (sort_order_wine asc with nulls last, then
  # name, Uncategorised last).
  #
  # Cards are serialized with `include_parameters: false`: the grouped view
  # never renders taste parameters, and reading them would cost one query per
  # wine (wine_taste_parameters) plus one per taste parameter for data the
  # response would then throw away. That also skips Wine#user_linked?, whose
  # EXISTS queries are only needed to decide which scores may be shown.
  def grouped
    per_group = params[:per_group].to_i
    per_group = 12 if per_group <= 0
    per_group = per_group.clamp(1, 50)

    # One window-function query returns up to `per_group` wines per category
    # (a wine with several categories yields one row per category).
    rows = Wine.find_by_sql([ <<~SQL, per_group ])
      SELECT sub.* FROM (
        SELECT wines.id, COALESCE(wc.category_id, 0) AS grouped_cat_id,
               COUNT(*) OVER (PARTITION BY COALESCE(wc.category_id, 0)) AS grouped_count,
               ROW_NUMBER() OVER (
                 PARTITION BY COALESCE(wc.category_id, 0)
                 ORDER BY wines.name, wines.id
               ) AS rn
        FROM wines
        LEFT JOIN wine_categories wc ON wc.wine_id = wines.id
      ) sub
      WHERE sub.rn <= ?
      ORDER BY sub.grouped_cat_id, sub.rn
    SQL

    wine_ids = rows.map(&:id).uniq
    wines_by_id = Wine.where(id: wine_ids)
                      .select(LIST_SELECT,
                              "(SELECT COUNT(*) FROM vintages WHERE vintages.wine_id = wines.id) AS list_vintages_count")
                      .eager_load(:producer).preload(:grapes, :regions, :categories)
                      .index_by(&:id)
    # Join image metadata separately so it does not multiply grape/region rows.
    ActiveRecord::Associations::Preloader.new(
      records: wines_by_id.values,
      associations: :images,
      scope: Image.eager_load(file_attachment: :blob)
    ).call
    vintage_counts = wines_by_id.transform_values { |wine| wine[:list_vintages_count].to_i }

    # Bucket each window row into its category group (0 == Uncategorised).
    # A wine in several categories yields one row per category, so the card is
    # serialized once and the same hash reused: identical payload, without
    # rebuilding (and re-allocating) the card for every group it appears in.
    groups = Hash.new { |h, k| h[k] = [] }
    liked_ids = Likes.liked_ids_for(wines_by_id.values, current_user)
    cards_by_wine_id = {}
    rows.each do |row|
      cat_id = row.grouped_cat_id == 0 ? nil : row.grouped_cat_id
      cards_by_wine_id[row.id] ||= WineListSerializer.new(wines_by_id[row.id], request.base_url,
                                                          vintage_counts, liked_ids: liked_ids,
                                                          user: current_user,
                                                          include_parameters: false).as_json
      groups[cat_id] << cards_by_wine_id[row.id]
    end

    category_counts = rows.to_h { |row| [ row.grouped_cat_id, row.grouped_count.to_i ] }
    uncategorised_count = category_counts.fetch(0, 0)

    # The group headers' categories are already loaded on the wines (preload
    # above), so reuse them instead of re-querying the same rows. Filtering on
    # `groups.key?` keeps the header set identical: a wine's category that
    # produced no window row (its rn fell past `per_group`) must not appear.
    categories = wines_by_id.values.flat_map(&:categories).uniq.select { |c| groups.key?(c.id) }
    ordered = categories.select { |c| c.sort_order_wine.present? }.sort_by { |c| [ c.sort_order_wine, c.name.to_s ] }
    unordered = categories.reject { |c| c.sort_order_wine.present? }.sort_by { |c| c.name.to_s }

    result = (ordered + unordered).map do |cat|
      { category: cat.name, count: category_counts[cat.id] || groups[cat.id].size, wines: groups[cat.id] }
    end

    if groups.key?(nil)
      result << { category: "Uncategorised", count: uncategorised_count, wines: groups[nil] }
    end

    render json: result
  end

  # GET /api/v1/wines/advanced_search
  # Complex, filter-driven wine search used by the wines page "Advanced
  # Search" form. Every parameter is optional; blank ones are ignored.
  # See Wine.advanced_search for the query construction (EXISTS-based,
  # index-friendly, no row duplication).
  def advanced_search
    wines = Wine.select(LIST_SELECT)
                .eager_load(:producer)
                .preload(:grapes, :regions, :categories,
                         wine_taste_parameters: :taste_parameter,
                         images: { file_attachment: :blob })
                .advanced_search(advanced_search_filters)
                .order(:name)

    return if render_paginated(wines) { |items| serialize_wines(items) }

    render json: serialize_wines(wines)
  end

  def show
    scope = Wine.eager_load(producer: :address)
                .preload(:vintages, :categories, :grapes, regions: :country,
                         wine_taste_parameters: :taste_parameter)
    wine = scope.find_by(slug: params[:id]) || scope.find(params[:id])
    ActiveRecord::Associations::Preloader.new(
      records: [ wine ], associations: :images,
      scope: Image.eager_load(file_attachment: :blob)
    ).call
    review_counts = Review.where(vintage_id: wine.vintages.map(&:id)).group(:vintage_id).count
    liked_ids = Likes.liked_ids_for([ wine ], current_user)
    render json: WineSerializer.new(wine, request.base_url, liked_ids: liked_ids,
                                    review_counts: review_counts, user: current_user).as_json
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Wine not found" }, status: :not_found
  end

  def create
    @wine = Wine.new(wine_params)
    authorize @wine
    if @wine.save
      # Follow notifications (issue #192): a new wine notifies its producer's followers.
      Notifications::EventPublisher.publish!(
        event_type: "wine.created", subject: @wine, actor: current_user
      )
      render json: WineSerializer.new(@wine, request.base_url,
                                      liked_ids: Likes.liked_ids_for([ @wine ], current_user),
                                      user: current_user).as_json, status: :created
    else
      render json: { errors: @wine.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def update
    @wine = Wine.find_by!(slug: params[:id])
    authorize @wine
    if @wine.update(wine_update_params)
      # Follow notifications (issue #192): meaningful public edits only.
      if Notifications::MeaningfulChangeDetector.meaningful_update?(@wine)
        Notifications::EventPublisher.publish!(
          event_type: "wine.updated", subject: @wine, actor: current_user
        )
      end
      render json: WineSerializer.new(@wine, request.base_url,
                                      liked_ids: Likes.liked_ids_for([ @wine ], current_user),
                                      user: current_user).as_json
    else
      render json: { errors: @wine.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def destroy
    @wine = Wine.find_by!(slug: params[:id])
    authorize @wine
    @wine.destroy
    head :no_content
  end

  # JSON endpoint used by the wine pickers (articles, reviews, grapes, regions
  # and the wine-package item form).
  #
  # Three shapes, all additive to the original name search:
  #   * ?q=barolo                 -> catalogue-wide name match
  #   * ?q=barolo&producer_id=7   -> name match, limited to that producer
  #   * ?producer_id=7            -> ALL of that producer's wines, so a picker
  #                                  can list them instead of making the user
  #                                  guess a wine name
  # With neither parameter the behaviour is unchanged (nothing is returned).
  def search
    query = params[:q].to_s.strip
    producer_id = params[:producer_id].presence

    wines =
      if query.present?
        scope = Wine.where("name ILIKE ?", "%#{query}%")
        scope = scope.where(producer_id: producer_id) if producer_id
        scope.includes(:vintages, :producer, :category).order(:name).limit(20)
      elsif producer_id
        Wine.where(producer_id: producer_id).includes(:vintages, :producer, :category).order(:name).limit(50)
      else
        Wine.none
      end

    render json: wines.map { |wine| wine_search_json(wine) }
  end

  private

  # --- advanced_search parameter parsing ---------------------------------

  def advanced_search_filters
    p = params
    filters = {
      # Free-text term matched (OR) against wine, producer, region, and grape
      # names — see Wine.advanced_search.
      q: p[:q].presence,
      name: p[:name].presence,
      producer_name: p[:producer_name].presence,
      color: p[:color].presence,
      closure: p[:closure].presence,
      sparkling: boolean_param(:sparkling),
      fortified: boolean_param(:fortified),
      country_id: integer_param(:country_id),
      region_ids: integer_array_param(:region_ids),
      grape_ids: integer_array_param(:grape_ids),
      alcohol_min: float_param(:alcohol_min),
      alcohol_max: float_param(:alcohol_max),
      vintage_year_min: integer_param(:vintage_year_min),
      vintage_year_max: integer_param(:vintage_year_max),
      price_min: float_param(:price_min),
      price_max: float_param(:price_max),
      score_min: float_param(:score_min),
      score_max: float_param(:score_max),
      published_from: date_param(:published_from),
      published_to: date_param(:published_to),
      drink_from_min: integer_param(:drink_from_min),
      drink_from_max: integer_param(:drink_from_max),
      drink_to_min: integer_param(:drink_to_min),
      drink_to_max: integer_param(:drink_to_max),
      taste_parameters: taste_parameter_filters
    }
    filters.compact
  end

  # Range filters for each searchable taste parameter, keyed by slug
  # (e.g. acidity_min / acidity_max). Scores are integers, so the bounds
  # are rounded to whole numbers to keep the binds valid for the column.
  def taste_parameter_filters
    Wine::TASTE_PARAMETER_FILTER_SLUGS.filter_map do |slug|
      min = float_param("#{slug}_min")
      max = float_param("#{slug}_max")
      next if min.blank? && max.blank?

      {
        slug: slug,
        min: min && min.round,
        max: max && max.round
      }
    end
  end

  def boolean_param(key)
    return nil if params[key].blank?

    ActiveModel::Type::Boolean.new.cast(params[key])
  end

  def integer_param(key)
    return nil if params[key].blank?

    Integer(params[key], exception: false)
  end

  def float_param(key)
    return nil if params[key].blank?

    Float(params[key], exception: false)
  end

  def date_param(key)
    return nil if params[key].blank?

    Date.parse(params[key].to_s)
  rescue ArgumentError
    nil
  end

  def integer_array_param(key)
    values = params[key]
    return nil if values.blank?

    Array(values).map { |v| Integer(v, exception: false) }.compact.uniq
  end

    def wine_search_json(wine)
    {
      id: wine.id,
      name: wine.name,
      slug: wine.slug,
      color: wine.color,
      producer: wine.producer ? { id: wine.producer.id, slug: wine.producer.slug, name: wine.producer.name } : nil,
      category: wine.category&.name,
      vintages: wine.vintages.order(year: :desc).map do |vintage|
        { id: vintage.id, year: vintage.year, no_vintage: vintage.no_vintage }
      end
    }
  end

  private

  def wine_params
    permitted = params.require(:wine).permit(
      :name, :color, :sparkling, :prompt, :closure, :alcohol_percentage, :volume_ml, :producer_id, :designation_name,
      :wine_profile_id,
      images: [],
      grape_ids: [],
      region_ids: [],
      category_ids: [],
      vintages_attributes: [ :id, :year, :prompt, :price, :no_vintage, :_destroy ],
      wine_taste_parameters_attributes: [ :id, :taste_parameter_id, :taste_parameter_slug, :score, :_destroy ]
    )

    # Convert taste_parameter_slug to taste_parameter_id
    if permitted[:wine_taste_parameters_attributes]
      permitted[:wine_taste_parameters_attributes].each do |attrs|
        if attrs[:taste_parameter_slug].present?
          tp = TasteParameter.find_by(slug: attrs[:taste_parameter_slug])
          attrs[:taste_parameter_id] = tp&.id
          attrs.delete(:taste_parameter_slug)
        end
      end
    end
    permitted
  end

  # Producer owners/managers may maintain their own catalogue, but may not move
  # a wine to another producer or bypass editorial-only destructive actions via
  # nested vintage attributes.
  def wine_update_params
    permitted = wine_params
    return permitted if current_user&.wine_manager?

    permitted.delete(:producer_id)
    Array(permitted[:vintages_attributes]).each { |attributes| attributes.delete(:_destroy) }
    permitted
  end
end
