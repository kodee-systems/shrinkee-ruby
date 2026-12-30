# frozen_string_literal: true

require 'json'
require_relative 'errors'

module Shrinkee
  # The image from one successful call. +original_kept+ is true when the original came back and was not billed.
  ImageResult = Struct.new(:data, :content_type, :request_id, :original_kept, keyword_init: true) do
    # The size, not the bytes: printing a result must not print the picture.
    def inspect
      "#<struct Shrinkee::ImageResult data=#{data.to_s.bytesize} bytes, content_type=#{content_type.inspect}, " \
        "request_id=#{request_id.inspect}, original_kept=#{original_kept.inspect}>"
    end
    alias_method :to_s, :inspect

    def pretty_print(printer)
      printer.text(inspect)
    end

    # Reads the answer of an image call.
    def self.from_response(response)
      type = response['Content-Type'].to_s.split(';').first.to_s.strip
      new(
        data: response.body.to_s,
        content_type: type.empty? ? 'application/octet-stream' : type,
        request_id: response['X-Request-Id'],
        original_kept: response['X-Shrinkee-Result'].to_s.strip.casecmp?('original-kept')
      )
    end
  end

  # What happened to one file of Client#process_many: a +result+ when +ok+, else an +error+.
  FileResult = Struct.new(:id, :ok, :result, :error, keyword_init: true)

  # Who an API key belongs to. +workspace_name+ is the workspace ID when it has no name.
  Whoami = Struct.new(
    :user_id, :api_key_id, :account_id, :organization, :workspace_id, :workspace_name, keyword_init: true
  ) do
    # Reads the answer of GET /v1/whoami.
    def self.from_response(response)
      payload = parse_object(response.body.to_s)
      raise not_json(response) unless payload

      names = %w[userId apiKeyId accountId organization workspaceId workspaceName]
      whoami = new(**members.zip(payload.values_at(*names).map(&:to_s)).to_h)
      whoami.workspace_name = whoami.workspace_id if whoami.workspace_name.empty?
      whoami
    end

    def self.not_json(response)
      ApiError.new('whoami response was not JSON', code: 'INVALID_RESPONSE', status: response.code.to_i,
                                                   request_id: response['X-Request-Id'])
    end

    def self.parse_object(body)
      payload = JSON.parse(body)
      payload if payload.is_a?(Hash)
    rescue JSON::ParserError
      nil
    end
    private_class_method :not_json, :parse_object
  end
end
