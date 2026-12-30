# frozen_string_literal: true

# A Rails controller: put it in app/controllers/uploads_controller.rb.
require 'shrinkee'

# Makes an uploaded image smaller before it is kept.
class UploadsController < ApplicationController
  SHRINKEE = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

  def create
    image = params[:image]
    return refuse('Send an image in the field "image"', 400) unless image
    return refuse('The image is larger than 50 MiB', 413) if image.size > 50.megabytes

    send_optimized(image)
  rescue Shrinkee::ApiError => e
    Rails.logger.error("#{e.status} #{e.code}: #{e.message}")
    refuse('The image could not be processed', [413, 422].include?(e.status) ? e.status : 502)
  end

  private

  def send_optimized(image)
    result = SHRINKEE.optimize(image.tempfile, format: 'webp')
    send_data result.data, type: result.content_type, disposition: 'inline'
  end

  def refuse(message, status)
    render json: { error: message }, status: status
  end
end
