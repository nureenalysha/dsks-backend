# config/initializers/cors.rb
# Allow frontend (Live Server) to talk to Rails API

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins 'http://127.0.0.1:5500',
            'http://127.0.0.1:5501',
            'http://127.0.0.1:5502',
            'http://localhost:5500',
            'http://localhost:5501',
            'http://localhost:3000',
            'null'

    resource '*',
      headers:     :any,
      methods:     [:get, :post, :put, :patch, :delete, :options, :head],
      credentials: false
  end
end