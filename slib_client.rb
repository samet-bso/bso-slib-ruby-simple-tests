require 'bundler/setup'
require 'savon'
require 'jwt'
require 'net/http'
require 'uri'
require 'json'
require 'openssl'

# ─── Configuration ───────────────────────────────────────────────────────────
# All values can be overridden via environment variables.

CONFIG = {
  address:              ENV.fetch('SLIB_ADDRESS',          'https://uat264.slib.network'),
  port:                 ENV.fetch('SLIB_PORT',             '443').to_i,
  client_id:            ENV.fetch('SLIB_CLIENT_ID',        'sas-api'),
  user_id:              ENV.fetch('SLIB_USER_ID',          'O_RCTA264'),
  private_key_path:     ENV.fetch('SLIB_PRIVATE_KEY_PATH', '/keys/private_key.pem'),
  access_token_path:    ENV.fetch('SLIB_TOKEN_PATH',       '/token'),
  token_validity_secs:  ENV.fetch('SLIB_TOKEN_VALIDITY',   '3600').to_i,
  debug:                ENV.fetch('SLIB_DEBUG',            'false') == 'true',
}

# ─── Token acquisition (OAuth2 JWT client_credentials) ───────────────────────

def get_token(cfg)
  uri = URI(cfg[:address])
  uri.port = cfg[:port]
  uri.path = cfg[:access_token_path]

  private_key = OpenSSL::PKey::RSA.new(File.read(cfg[:private_key_path]))

  now = Time.now.to_i
  payload = {
    iss: cfg[:client_id],
    sub: cfg[:client_id],
    aud: uri.to_s,
    iat: now,
    exp: now + cfg[:token_validity_secs],
    jti: SecureRandom.uuid,
  }

  jwt = JWT.encode(payload, private_key, 'RS256')

  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true
  http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # mirrors the source app

  request = Net::HTTP::Post.new(uri.request_uri)
  request.set_form_data(
    grant_type:            'client_credentials',
    client_id:             cfg[:client_id],
    client_assertion_type: 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer',
    client_assertion:      jwt,
  )

  response = http.request(request)
  raise "Token request failed: #{response.code} – #{response.body}" unless response.is_a?(Net::HTTPSuccess)

  JSON.parse(response.body)['access_token']
end

# ─── Savon client factory ─────────────────────────────────────────────────────

def build_client(cfg, endpoint, token)
  uri = URI(cfg[:address])
  uri.port = cfg[:port]
  uri.path = "/#{cfg[:client_id]}/#{endpoint}"
  uri.query = 'wsdl'

  Savon.client(
    wsdl:             uri.to_s,
    ssl_verify_mode:  :none,
    headers:          { 'Authorization' => "Bearer #{token}", 'SoapAction' => '' },
    soap_version:     1,
    pretty_print_xml: cfg[:debug],
    log:              cfg[:debug],
  )
end

# ─── SOAP call helper ─────────────────────────────────────────────────────────

def soap_call(client, service, parameters, attributes = {}, user_id:)
  message = {
    arg0: {
      tracker: {
        ploguti: user_id,
        isitori: '?',
        iextses: '?',
        iextreq: '?',
        cadhint: '264',
        busecac: '?',
        clangue: '?',
        cdspadh: '?',
      },
    }.merge(parameters),
  }
  message[:arg0][:attributes!] = attributes unless attributes.empty?

  client.call(service.to_sym, message: message).body
rescue Savon::SOAPFault => e
  { error: 'SOAP Fault', message: e.message, details: e.to_hash }
rescue Savon::HTTPError => e
  { error: 'HTTP Error', message: e.message }
end

# ─── Hardcoded demo requests ──────────────────────────────────────────────────

def run_demo(cfg, token)
  ti_client = build_client(cfg, 'TiWebService', token)
  bc_client  = build_client(cfg, 'BcWebService',  token)

  # 1. List available operations (no token needed for WSDL introspection)
  puts "\n=== TiWebService operations ==="
  pp ti_client.operations.sort

  # 2. GET third party by mnemonic
  mnemonic = ENV.fetch('DEMO_MNEMONIC', 'RCTA264')
  puts "\n=== get_third_party (#{mnemonic}) ==="
  result = soap_call(ti_client, :get_third_party, { mnemonic: mnemonic }, {}, user_id: cfg[:user_id])
  pp result

  # 3. GET accounts for that third party
  puts "\n=== get_third_party_accounts (#{mnemonic}) ==="
  result = soap_call(bc_client, :get_third_party_accounts, { thirdpartyMnemonic: mnemonic }, {}, user_id: cfg[:user_id])
  pp result
end

# ─── Entry point ─────────────────────────────────────────────────────────────

puts "Config: #{CONFIG.reject { |k, _| k == :private_key_path }.inspect}"

token = get_token(CONFIG)
puts "\nToken acquired: #{token[0..20]}..."

run_demo(CONFIG, token)
