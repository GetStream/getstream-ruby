# frozen_string_literal: true

require 'logger'

module GetStreamRuby

  class Configuration

    attr_accessor :api_key, :api_secret, :base_url, :timeout, :logger, :faraday_adapter, :faraday_adapter_options,
                  :connection_keep_alive, :max_conns_per_host, :idle_timeout, :connect_timeout,
                  :request_timeout, :http_client, :log_bodies, :retry_config

    def initialize(api_key: nil, api_secret: nil, use_env: true, **options)
      http_options = options[:http_options] || {}

      assign_credentials_and_url(api_key, api_secret, options[:base_url], use_env: use_env)
      assign_timeouts_and_pool(options, use_env: use_env)
      assign_adapter(options, http_options)
      assign_keep_alive(options, http_options)

      # Keep @timeout in sync with @request_timeout for backwards compatibility.
      @timeout = @request_timeout
      @http_client = options[:http_client]
      @logger = options[:logger]
      @log_bodies = options[:log_bodies] || false
      @retry_config = options[:retry_config] || RetryConfig.new
    end

    def valid?
      !api_key.nil? && !api_key.to_s.strip.empty? &&
        !api_secret.nil? && !api_secret.to_s.strip.empty?
    end

    def validate!
      raise ConfigurationError, 'API key is required' if api_key.nil? || api_key.to_s.strip.empty?
      raise ConfigurationError, 'API secret is required' if api_secret.nil? || api_secret.to_s.strip.empty?
    end

    def dup
      Configuration.new(
        api_key: @api_key,
        api_secret: @api_secret,
        base_url: @base_url,
        timeout: @timeout,
        request_timeout: @request_timeout,
        max_conns_per_host: @max_conns_per_host,
        idle_timeout: @idle_timeout,
        connect_timeout: @connect_timeout,
        http_client: @http_client,
        faraday_adapter: @faraday_adapter,
        faraday_adapter_options: @faraday_adapter_options.dup,
        connection_keep_alive: @connection_keep_alive,
        logger: @logger,
        log_bodies: @log_bodies,
        retry_config: @retry_config,
      )
    end

    # Emit the `client.initialized` INFO event once at construction (structured
    # logging spec §6.1). A no-op when no logger is configured: unlike
    # `warn_pool_fallback` below, a quiet start-up here is expected, not a
    # silently-swallowed problem, so there is no $stdout fallback.
    def log_pool_config_to(logger)
      return if logger.nil?

      fields = {
        'stream.sdk.name' => 'getstream-ruby',
        'stream.sdk.version' => VERSION,
        'stream.client.max_conns_per_host' => @max_conns_per_host,
        'stream.client.idle_timeout_seconds' => @idle_timeout,
        'stream.client.connect_timeout_seconds' => @connect_timeout,
        'stream.client.request_timeout_seconds' => @request_timeout,
        'stream.client.gzip_enabled' => true,
        'stream.client.user_http_client' => !@http_client.nil?,
        'stream.client.log_bodies' => @log_bodies,
      }
      logger.info { "client.initialized #{fields.map { |k, v| "#{k}=#{v}" }.join(' ')}" }
    end

    # Emit a WARNING that the requested adapter could not be built and pooling
    # is disabled (CHA-2956). A fallback must never be silent, so unlike the
    # structured-logging events below, this uses a default $stdout logger when
    # none is configured.
    def warn_pool_fallback(fallback_adapter, error)
      warn_logger = @logger || Logger.new($stdout).tap { |l| l.level = Logger::WARN }
      warn_logger.warn(
        LogRedaction.sanitize(
          "Falling back to #{fallback_adapter}: could not configure net_http_persistent " \
          "(#{LogRedaction.redact_message(error.message)})",
        ),
      )
    end

    # Class method to create configuration with overrides
    def self.with_overrides(overrides = {})
      new(**overrides)
    end

    # Method 1: Manual configuration (no environment variables)
    def self.manual(api_key:, api_secret:, **options)
      new(api_key: api_key, api_secret: api_secret, use_env: false, **options)
    end

    # Method 2: .env file (loads .env file via dotenv gem, falls back to env vars)
    def self.from_env
      require 'dotenv/load' if File.exist?('.env') && !File.empty?('.env') && !defined?(Dotenv)
      new(use_env: true)
    end

    # Method 3: Environment variables (no .env file, direct system env)
    def self.from_system_env
      new(use_env: true)
    end

    private

    def default_adapter_options
      {}
    end

    def assign_credentials_and_url(api_key, api_secret, base_url, use_env:)
      if use_env
        @api_key = api_key || ENV.fetch('STREAM_API_KEY', nil)
        @api_secret = api_secret || ENV.fetch('STREAM_API_SECRET', nil)
        @base_url = base_url || ENV.fetch('STREAM_BASE_URL', nil) || 'https://chat.stream-io-api.com'
      else
        @api_key = api_key
        @api_secret = api_secret
        @base_url = base_url || 'https://chat.stream-io-api.com'
      end
    end

    def assign_timeouts_and_pool(options, use_env:)
      timeout = options[:timeout]
      request_timeout = options[:request_timeout]
      max_conns_per_host = options[:max_conns_per_host]
      idle_timeout = options[:idle_timeout]
      connect_timeout = options[:connect_timeout]

      if use_env
        env_request_timeout = ENV.fetch('STREAM_REQUEST_TIMEOUT', nil) || ENV.fetch('STREAM_TIMEOUT', nil)
        @request_timeout = (request_timeout || timeout || env_request_timeout || 30).to_f
        @max_conns_per_host = (max_conns_per_host || ENV.fetch('STREAM_MAX_CONNS_PER_HOST', nil) || 100).to_i
        # 25s sits under GCP SSL-proxy idle (~30s) and AWS ALB idle (60s) so
        # net_http_persistent drops the conn before the LB does (CHA-4943).
        @idle_timeout = (idle_timeout || ENV.fetch('STREAM_IDLE_TIMEOUT', nil) || 25).to_f
        @connect_timeout = (connect_timeout || ENV.fetch('STREAM_CONNECT_TIMEOUT', nil) || 10).to_f
      else
        @request_timeout = (request_timeout || timeout || 30).to_f
        @max_conns_per_host = (max_conns_per_host || 100).to_i
        @idle_timeout = (idle_timeout || 25).to_f
        @connect_timeout = (connect_timeout || 10).to_f
      end
    end

    def assign_adapter(options, http_options)
      faraday_adapter = options[:faraday_adapter] || http_options[:faraday_adapter]
      faraday_adapter_options = options[:faraday_adapter_options] || http_options[:faraday_adapter_options]
      @faraday_adapter = (faraday_adapter || ENV.fetch('STREAM_FARADAY_ADAPTER', nil))&.to_sym
      @faraday_adapter_options = faraday_adapter_options || default_adapter_options
    end

    def assign_keep_alive(options, http_options)
      connection_keep_alive = if options.key?(:connection_keep_alive)
                                options[:connection_keep_alive]
                              else
                                http_options[:connection_keep_alive]
                              end
      @connection_keep_alive = if connection_keep_alive.nil?
                                 ENV.fetch('STREAM_CONNECTION_KEEP_ALIVE', 'true') == 'true'
                               else
                                 connection_keep_alive
                               end
    end

  end

end
