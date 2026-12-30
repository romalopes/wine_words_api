class Api::V1::NewsletterConfirmationsController < ApplicationController
  skip_before_action :authenticate_user!

  # GET /api/v1/newsletter/confirm?token=...
  def show
    token = params[:token]
    return render json: generic_error, status: :unprocessable_entity if token.blank?

    result = Newsletter::ConfirmService.call(token)

    if result.success
      render json: { status: "success", message: "Subscription confirmed successfully" }, status: :ok
    else
      render json: generic_error, status: :unprocessable_entity
    end
  end

  private

  def generic_error
    {
      status: "error",
      message: "Invalid or expired confirmation link. Please try subscribing again."
    }
  end
end
