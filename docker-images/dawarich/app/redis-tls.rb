require 'openssl'
require 'redis'
require 'redis-client'

module HomelabRedisTLS
  def self.client_params(params)
    (params || {}).merge(
      cert: OpenSSL::X509::Certificate.new(File.read('/homelab/certs/redis-client/app/client.crt')),
      key: OpenSSL::PKey.read(File.read('/homelab/certs/redis-client/app/client.key'))
    )
  end

  module RedisOptions
    def _parse_options(options)
      parsed = super
      if parsed[:host] == 'redis' && (parsed[:scheme] == 'rediss' || parsed[:ssl])
        parsed[:ssl_params] = HomelabRedisTLS.client_params(parsed[:ssl_params])
      end
      parsed
    end
  end

  module RedisClientOptions
    def initialize(**options)
      super
      if host == 'redis' && ssl?
        @ssl_params = HomelabRedisTLS.client_params(@ssl_params)
      end
    end
  end
end

Redis::Client.prepend(HomelabRedisTLS::RedisOptions)
RedisClient::Config.prepend(HomelabRedisTLS::RedisClientOptions)
