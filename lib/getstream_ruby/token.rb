# frozen_string_literal: true

require 'jwt'

module GetStreamRuby

  # User-token generation mixed into Client (kept in its own file to stay under
  # Metrics/ClassLength; relies on Client's @configuration same as if it lived
  # on the class directly).
  module Token

    # Generate a user token, signed with this client's API secret.
    #
    # Hand it to a frontend SDK so it can authenticate as that user. The token
    # carries `user_id` and `iat`; pass `expiration` to add an `exp` claim, and
    # any further claims the API accepts as keyword arguments.
    #
    # @param user_id [String] the user the token authenticates
    # @param expiration [Integer, nil] seconds from now until the token expires;
    #   omit for a token that does not expire
    # @param claims [Hash] additional JWT claims, such as `role:` or `channel_cids:`;
    #   `user_id` and `iat` are set by this method and cannot be overridden here
    # @return [String] the signed JWT
    # @raise [ArgumentError] if user_id is missing or empty
    #
    # @example
    #   client.create_token('alice')
    #   client.create_token('alice', expiration: 3600, role: 'admin')
    def create_token(user_id, expiration: nil, **claims)
      raise ArgumentError, 'user_id is required' if user_id.nil? || user_id.to_s.empty?

      now = Time.now.to_i
      # Fixed claims merge last so a splatted caller hash cannot re-target the token.
      payload = claims.merge(user_id: user_id.to_s, iat: now - Client::AUTH_IAT_LEEWAY_SECONDS)
      payload[:exp] = now + expiration unless expiration.nil?

      JWT.encode(payload, @configuration.api_secret, 'HS256')
    end

  end

end
