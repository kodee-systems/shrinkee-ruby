# frozen_string_literal: true

require_relative 'errors'

module Shrinkee
  # The endpoint and the form fields of one image job, checked before anything is sent.
  # A keyword that the job does not know raises ArgumentError: the image would be billed without it.
  class Job
    FORMATS = %w[webp avif jpeg png jxl].freeze
    RESIZE_MODES = %w[fit cover contain inside outside].freeze

    # The path of the endpoint and the fields of the form.
    attr_reader :path, :fields

    # A job of #process or #optimize.
    def self.process(path, format: nil, quality: nil, max_width: nil, max_height: nil)
      check_output!(format, quality)
      check_positive!(max_width: max_width, max_height: max_height)
      new(path, format: format, quality: quality, max_width: max_width, max_height: max_height)
    end

    # A job of #resize.
    def self.resize(width: nil, height: nil, resize_mode: nil, format: nil, quality: nil)
      raise ApiError.invalid('resize requires width or height') if width.nil? && height.nil?

      check_positive!(width: width, height: height)
      check_choice!(resize_mode, RESIZE_MODES, 'resize_mode must be fit, cover, contain, inside or outside')
      check_output!(format, quality)
      new('/v1/resize', width: width, height: height, resize_mode: resize_mode, format: format, quality: quality)
    end

    # The job that Client#process_many runs on each file.
    def self.for_operation(operation, **options)
      case operation
      when 'optimize' then process('/v1/optimize', **options)
      when 'resize' then resize(**options)
      else raise ApiError.invalid('operation must be optimize or resize')
      end
    end

    def self.check_output!(format, quality)
      check_choice!(format, FORMATS, 'format must be webp, avif, jpeg, png or jxl')
      return if quality.nil? || (quality.is_a?(Integer) && (1..100).cover?(quality))

      raise ApiError.invalid('quality must be an integer from 1 to 100')
    end

    def self.check_positive!(**values)
      values.compact.each do |name, value|
        raise ApiError.invalid("#{name} must be a positive integer") unless value.is_a?(Integer) && value.positive?
      end
    end

    def self.check_choice!(value, allowed, message)
      raise ApiError.invalid(message) unless value.nil? || allowed.include?(value.to_s)
    end
    private_class_method :new, :check_output!, :check_positive!, :check_choice!

    def initialize(path, **fields)
      @path = path
      @fields = fields.compact.transform_values(&:to_s)
    end
  end
end
