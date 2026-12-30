# frozen_string_literal: true

require 'pathname'
require_relative 'errors'

module Shrinkee
  # What the caller passed as one file.
  class Input
    SOURCE_KEYS = %i[file path bytes io].freeze
    HASH_KEYS = (SOURCE_KEYS + %i[id name]).freeze

    # Takes every form that Client accepts. It never raises: a wrong form is reported by #read.
    def self.wrap(file)
      case file
      when Hash then from_hash(file.transform_keys(&:to_sym))
      when Array then from_pair(file)
      else new(file)
      end
    end

    def self.from_hash(hash)
      sources = hash.values_at(*SOURCE_KEYS).compact
      unknown = hash.keys - HASH_KEYS
      problem = "unknown key in a file: #{unknown.join(', ')}" unless unknown.empty?
      problem ||= 'set only one of file, path, bytes and io' if sources.size > 1
      new(sources.first, id: hash[:id], name: hash[:name], problem: problem)
    end

    def self.from_pair(pair)
      return new(nil, problem: 'a file given as a list is [id, file]') unless pair.size == 2

      new(pair[1], id: pair[0])
    end
    private_class_method :from_hash, :from_pair

    def initialize(source, id: nil, name: nil, problem: nil)
      @source = source.is_a?(Pathname) ? source.to_s : source
      @id = id
      @name = name
      @problem = problem
    end

    # The caller's ID, else the path, else the position in the list.
    def id(position)
      return @id.to_s unless @id.nil?

      path? ? @source : position.to_s
    end

    # The file name to send.
    def name
      @name || (path? ? File.basename(@source) : 'image')
    end

    # The bytes of the image. A missing, unreadable or empty file is an INVALID_REQUEST.
    def read(max_bytes: nil)
      raise ApiError.invalid(@problem) if @problem

      check_size!(known_size, max_bytes)
      data = read_source
      check_size!(data.bytesize, max_bytes)
      raise ApiError.invalid('the file is empty') if data.empty?

      data
    rescue IOError, SystemCallError => e
      raise ApiError.invalid("the file cannot be read: #{e.message}")
    end

    private

    def path?
      @source.is_a?(String) && File.file?(@source)
    rescue ArgumentError, SystemCallError
      false
    end

    # A binary String (what File.binread returns) is the picture itself, unless it names a file.
    # Any other String is a path.
    def read_source
      return File.binread(@source) if path?
      return @source.read.to_s.b if @source.respond_to?(:read)
      return @source.b if @source.is_a?(String) && @source.encoding == Encoding::BINARY

      raise ApiError.invalid(not_found)
    end

    # A String that cannot be a path is most likely an image read as text: the message must not repeat it.
    def not_found
      text = @source.to_s
      return "file not found: #{text}" if text.valid_encoding? && text.bytesize <= 4096 && !text.include?("\0")

      'the String is neither the path of a file nor binary image data (see String#b)'
    end

    def known_size
      return File.size(@source) if path?

      @source.bytesize if @source.is_a?(String)
    end

    def check_size!(size, max_bytes)
      raise ApiError.too_large(size) if size && max_bytes && size > max_bytes
    end
  end
end
