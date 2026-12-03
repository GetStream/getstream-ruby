# frozen_string_literal: true

require 'spec_helper'
require 'jwt'

# User token (JWT) generation. These tokens go to frontend SDKs, so the claims
# have to match what the API expects and `exp` has to be an absolute timestamp
# derived from a duration the caller gives in seconds.
RSpec.describe 'user token' do

  let(:secret) { 's' }
  let(:client) { GetStreamRuby.manual(api_key: 'k', api_secret: secret) }

  def decode(token)
    JWT.decode(token, secret, true, algorithm: 'HS256').first
  end

  it 'carries the user id' do

    expect(decode(client.create_token('alice'))['user_id']).to eq('alice')

  end

  it 'omits exp when no expiration is given' do

    expect(decode(client.create_token('alice'))).not_to have_key('exp')

  end

  it 'turns an expiration in seconds into an absolute exp claim' do

    before = Time.now.to_i
    payload = decode(client.create_token('alice', expiration: 3600))
    after = Time.now.to_i

    expect(payload['exp']).to be >= (before + 3600)
    expect(payload['exp']).to be <= (after + 3600)

  end

  it 'backdates iat by the same leeway as the server token' do

    before = Time.now.to_i
    iat = decode(client.create_token('alice'))['iat']
    after = Time.now.to_i

    leeway = GetStreamRuby::Client::AUTH_IAT_LEEWAY_SECONDS
    expect(iat).to be >= (before - leeway)
    expect(iat).to be <= (after - leeway)

  end

  it 'does not let extra claims override the user id or iat' do

    payload = decode(client.create_token('alice', user_id: 'bob', iat: 0))

    expect(payload['user_id']).to eq('alice')
    expect(payload['iat']).to be > 0

  end

  it 'passes extra claims through' do

    payload = decode(client.create_token('alice', role: 'admin', channel_cids: ['messaging:general']))

    expect(payload['role']).to eq('admin')
    expect(payload['channel_cids']).to eq(['messaging:general'])

  end

  it 'rejects a missing or empty user id' do

    expect { client.create_token(nil) }.to raise_error(ArgumentError)
    expect { client.create_token('') }.to raise_error(ArgumentError)

  end

end
