# frozen_string_literal: true

require 'securerandom'

module Shrinkee
  # A multipart/form-data body with one file and the fields of a job.
  class Multipart
    # A quote or a line break would end the header value early.
    ESCAPES = { '"' => '%22', "\r" => '%0D', "\n" => '%0A' }.freeze

    # The Content-Type header and the body.
    attr_reader :content_type, :body

    def initialize(data, filename, fields)
      boundary = "----shrinkee#{SecureRandom.hex(12)}"
      @content_type = "multipart/form-data; boundary=#{boundary}"
      @body = +''.b
      add(boundary, file_headers(filename), data)
      fields.each { |name, value| add(boundary, "Content-Disposition: form-data; name=\"#{name}\"\r\n", value) }
      @body << "--#{boundary}--\r\n"
    end

    private

    def file_headers(filename)
      safe = filename.to_s.b.gsub(/["\r\n]/, ESCAPES)
      'Content-Disposition: form-data; name="file"; filename="'.b + safe +
        "\"\r\nContent-Type: application/octet-stream\r\n".b
    end

    def add(boundary, headers, value)
      @body << "--#{boundary}\r\n" << headers.b << "\r\n" << value.b << "\r\n"
    end
  end
end
