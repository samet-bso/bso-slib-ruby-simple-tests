FROM ruby:3.2-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential \
      libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY Gemfile Gemfile.lock* ./
RUN bundle install --without development test

COPY slib_client.rb .

# Mount your private key at /keys/private_key.pem (see docker-compose.yml)
VOLUME ["/keys"]

CMD ["ruby", "slib_client.rb"]
