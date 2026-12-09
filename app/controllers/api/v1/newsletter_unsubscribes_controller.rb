class Api::V1::NewsletterUnsubscribesController < ApplicationController
  skip_before_action :authenticate_user!

  # POST /api/v1/newsletter/unsubscribe
  # Expects: { token: "..." } or authenticated user
  def create
    token = params[:token]

    result = if token.present?
               Newsletter::UnsubscribeService.call(raw_token: token)
             elsif current_user
               Newsletter::UnsubscribeService.call(user: current_user)
             else
               OpenStruct.new(success: false, message: 'Authentication required')
             end

    if result.success
      render json: { status: 'success', message: 'You have been unsubscribed' }, status: :ok
    else
      render json: { status: 'error', message: result.message }, status: :unprocessable_entity
    end
  end
end