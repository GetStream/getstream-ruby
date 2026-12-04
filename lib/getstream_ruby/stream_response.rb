# frozen_string_literal: true

module GetStreamRuby

  class StreamResponse

    def initialize(data)
      @data = data
    end

    # An unknown plain name reads as nil because the API omits empty optional fields.
    # A name with a ?/!/= suffix is a real NoMethodError.
    def method_missing(method_name, *_args)
      return super unless method_name.to_s.match?(/\A\w+\z/)

      self[method_name]
    end

    def [](key)
      wrap(raw(key))
    end

    def key?(key)
      @data.is_a?(Hash) && (@data.key?(key.to_s) || @data.key?(key.to_s.to_sym))
    end

    def fetch(key, *default)
      return self[key] if key?(key)
      return yield(key) if block_given?
      return default.first unless default.empty?

      raise KeyError, "key not found: #{key.inspect}"
    end

    def dig(key, *rest)
      value = self[key]
      return value if rest.empty? || value.nil?
      raise TypeError, "#{value.class} does not have #dig method" unless value.respond_to?(:dig)

      value.dig(*rest)
    end

    def respond_to_missing?(method_name, include_private = false)
      key = method_name.to_s
      (@data.is_a?(Hash) && (@data.key?(key) || @data.key?(key.to_sym))) || super
    end

    def to_h
      @data
    end

    def to_json(*args)
      @data.to_json(*args)
    end

    def inspect
      "#<GetStreamRuby::StreamResponse:0x#{object_id.to_s(16)} @data=#{@data.inspect}>"
    end

    private

    def raw(key)
      return unless @data.is_a?(Hash)

      @data.key?(key.to_s) ? @data[key.to_s] : @data[key.to_s.to_sym]
    end

    def wrap(value)
      case value
      when Hash then StreamResponse.new(value)
      when Array then value.map { |item| item.is_a?(Hash) ? StreamResponse.new(item) : item }
      else value
      end
    end

  end

end
