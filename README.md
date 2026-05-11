# SLIB SOAP – standalone Ruby tester

Minimal Ruby client that authenticates with SLIB via JWT/OAuth2, then fires a handful of hardcoded SOAP requests.  
Extracted directly from `bso-parcours-kyc-main`.

## How it works

```
1. Build JWT (RS256) signed with your private key
2. POST to /token → receive Bearer access_token
3. Build Savon SOAP client against ?wsdl endpoint
4. Call operations (get_third_party, get_third_party_accounts …)
5. Print response hashes
```

## Setup

```bash
cp .env.example .env        # fill in your real values
mkdir -p keys
cp /path/to/your/private_key.pem keys/private_key.pem
```

## Run

```bash
docker compose --env-file .env up --build
```

Or without Docker Compose:

```bash
docker build -t slib-test .
docker run --rm \
  -v $(pwd)/keys:/keys:ro \
  -e SLIB_ADDRESS=https://uat264.slib.network \
  -e SLIB_CLIENT_ID=sas-api \
  -e SLIB_USER_ID=O_RCTA264 \
  -e DEMO_MNEMONIC=RCTA264 \
  slib-test
```

## Environment variables

| Variable | Default | Description |
|---|---|---|
| `SLIB_ADDRESS` | `https://uat264.slib.network` | Base URL |
| `SLIB_PORT` | `443` | Port |
| `SLIB_CLIENT_ID` | `sas-api` | OAuth client ID and WSDL path prefix |
| `SLIB_USER_ID` | `O_RCTA264` | User ID injected in every SOAP tracker |
| `SLIB_PRIVATE_KEY_PATH` | `/keys/private_key.pem` | RSA private key inside container |
| `SLIB_TOKEN_PATH` | `/token` | Token endpoint path |
| `SLIB_TOKEN_VALIDITY` | `3600` | JWT `exp` offset in seconds |
| `SLIB_DEBUG` | `false` | Print raw SOAP XML |
| `DEMO_MNEMONIC` | `RCTA264` | Third-party mnemonic for the demo calls |

## CI – build & push to Scaleway

The workflow [`.github/workflows/publish.yml`](.github/workflows/publish.yml) triggers on every push to `main`.  
It mirrors the pattern from `bso-slib-mock`.

Set **one** GitHub repository secret (Settings → Secrets → Actions):

| Secret | Description |
|---|---|
| `SCW_SECRET_KEY` | Your Scaleway secret key |

The image is pushed to `rg.fr-par.scw.cloud/bso-dev/bso-slib-ruby-simple-tests` tagged with `latest` and the short commit SHA. A matching git tag is also created on the repo.

## Adding more requests

Edit `slib_client.rb` → `run_demo`. Every call follows the same pattern:

```ruby
result = soap_call(
  ti_client,           # Savon client for TiWebService (or bc_client for BcWebService)
  :get_third_party,    # SOAP operation name (symbol)
  { mnemonic: 'XYZ' }, # parameters merged into arg0
  {},                  # optional xsi:type attributes (e.g. { thirdParty: { 'xsi:type' => 'tns:physicalThirdParty' } })
  user_id: cfg[:user_id]
)
pp result
```

Available services on `TiWebService`: printed at startup by `ti_client.operations.sort`.
