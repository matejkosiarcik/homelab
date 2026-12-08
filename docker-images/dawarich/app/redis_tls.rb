require 'openssl'
require 'redis'
require 'redis-client'

# Configure mutual TLS for Dawarich Redis connections
module HomelabRedisTLS
  # Add a client certificate to Redis TLS connection parameters
  def self.client_params(params)
    (params || {}).merge(
      cert: OpenSSL::X509::Certificate.new(File.read('/homelab/certs/redis-client/app/client.crt')),
      key: OpenSSL::PKey.read(File.read('/homelab/certs/redis-client/app/client.key'))
    )
  end

  # Configure Redis gem connection options
  module RedisOptions
    def _parse_options(options)
      parsed = super
      if parsed[:host] == 'redis' && (parsed[:scheme] == 'rediss' || parsed[:ssl])
        parsed[:ssl_params] = HomelabRedisTLS.client_params(parsed[:ssl_params])
      end
      parsed
    end
  end

  # Configure redis-client connection options
  module RedisClientOptions
    def initialize(**options)
      super
      return unless host == 'redis' && ssl?

      @ssl_params = HomelabRedisTLS.client_params(@ssl_params)
    end
  end
end

Redis::Client.prepend(HomelabRedisTLS::RedisOptions)
RedisClient::Config.prepend(HomelabRedisTLS::RedisClientOptions)
