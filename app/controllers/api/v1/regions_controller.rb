class Api::V1::RegionsController < ApplicationController
  audit_actions :create, :update, :destroy

  def log_description
    "#{audit_verb} region \"#{@region.name}\""
  end

  def log_objects
    [ @region, @region&.country ].compact
  end

  # Regions are read publicly (used by the wine-form picker).
  # Create/update/destroy is restricted to wine managers.
  before_action :authenticate_user!, except: [ :index, :show, :tree ]
  before_action :set_region, only: [ :update, :destroy, :link_wine, :link_producer ]

  def index
    regions = Region.includes(:country, :parent).order(:name)
    return if render_paginated(regions) { |items| items.map { |r| region_json(r) } }
    render json: regions.limit(50).map { |r| region_json(r) }
  end

  def tree
    tree_data = Region.build_tree
    render json: tree_data
  end

  def show
    # Load the region with its hierarchy path. Wines are NOT embedded: the
    # client fetches them via GET /api/v1/wines?region_id=... (paginated, lean
    # WineListSerializer), so embedding every wine with the full
    # WineSerializer was pure N+1 overhead for data no client reads.
    region = Region.includes(:country, parent: :country)
                    .where(slug: params[:id])
                    .or(Region.includes(:country, parent: :country).where(id: params[:id]))
                    .first

    if region
      authorize region
      render json: region_with_path(region)
    else
      render json: { error: "Region not found" }, status: :not_found
    end
  end

  def region_with_path(region)
    path = region.full_path
    {
      id: region.id,
      slug: region.slug,
      name: region.name,
      country_id: region.country_id,
      country: region.country ? {
        id: region.country.id,
        slug: region.country.slug,
        name: region.country.name,
        code: region.country.code,
        flag_emoji: region.country.flag_emoji
      } : nil,
      parent_id: region.parent_id,
      parent_name: region.parent_id ? region.parent&.name : nil,
      is_state: region.is_state,
      is_appellation: region.is_appellation,
      full_path: path
    }
  end

  def link_wine
    authorize @region, :link_wine?
    wine = Wine.find_by(slug: params[:wine_id]) || Wine.find_by(id: params[:wine_id])
    unless wine
      return render json: { error: "Wine not found" }, status: :not_found
    end

    wine.regions << @region unless wine.regions.include?(@region)
    render json: region_with_path(@region)
  end

  # POST /api/v1/regions/:id/link_producer — add the producer to this region.
  def link_producer
    authorize @region, :link_producer?

    producer = Producer.find_by(slug: params[:producer_id]) || Producer.find_by(id: params[:producer_id])
    return render json: { error: "Producer not found" }, status: :not_found unless producer

    producer.regions << @region unless producer.regions.include?(@region)
    render json: { id: @region.id, name: @region.name, linked: true }
  end

  def create
    region = Region.new(region_params)
    authorize region
    if region.save
      render json: region_json(region), status: :created
    else
      render json: { errors: region.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def update
    authorize @region
    if @region.update(region_params)
      render json: region_json(@region)
    else
      render json: { errors: @region.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def destroy
    authorize @region
    @region.destroy
    head :no_content
  end

  private

  def set_region
    @region = Region.includes(:country, :parent).find_by(slug: params[:id]) ||
              Region.includes(:country, :parent).find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Region not found" }, status: :not_found
  end

  def region_json(region)
    {
      id: region.id,
      slug: region.slug,
      name: region.name,
      country_id: region.country_id,
      country: region.country ? { id: region.country.id, name: region.country.name, code: region.country.code, flag_emoji: region.country.flag_emoji } : nil,
      parent_id: region.parent_id,
      parent_name: region.parent_id ? region.parent&.name : nil,
      is_state: region.is_state,
      is_appellation: region.is_appellation
    }
  end

  def region_params
    params.require(:region).permit(:name, :country_id, :parent_id, :is_state, :is_appellation)
  end
end
