Rails.application.routes.draw do
  namespace :api do
    # Auth
    post   '/login',  to: 'auth#login'
    delete '/logout', to: 'auth#logout'

    # Students
    get    '/students',     to: 'students#index'
    get    '/students/:id', to: 'students#show'
    post   '/students',     to: 'students#create'
    put    '/students/:id', to: 'students#update'
    delete '/students/:id', to: 'students#destroy'

    # Bookings
    get  '/bookings',             to: 'bookings#index'
    get  '/bookings/student/:id', to: 'bookings#student_bookings'
    post '/bookings',             to: 'bookings#create'
    put  '/bookings/:id',         to: 'bookings#update'

    # Auto Scheduling
    post '/bookings/auto_schedule',    to: 'bookings#auto_schedule'
    post '/bookings/fill_empty_slots', to: 'bookings#fill_empty_slots'
    get  '/bookings/waitlist',         to: 'bookings#waitlist'
    get  '/bookings/dashboard_stats',  to: 'bookings#dashboard_stats'

    # Student availability
    get  '/students/:id/availability',       to: 'students#get_availability'
    put  '/students/:id/availability',       to: 'students#set_availability'

    # License history
    get  '/students/:id/license_history',    to: 'license_history#index'
    post '/students/:id/license_history',    to: 'license_history#create'

    # Instructors
    get '/instructors',                       to: 'instructors#index'
    get '/instructors/:id',                   to: 'instructors#show'
    put '/instructors/:id/availability',      to: 'instructors#set_availability'

    # Schedules — named routes BEFORE /:id to avoid conflicts
    get    '/schedules/available',              to: 'schedules#available'
    get    '/schedules/calendar_availability',  to: 'schedules#calendar_availability'
    delete '/schedules/week',                   to: 'schedules#clear_week'
    get    '/schedules',                        to: 'schedules#index'
    post   '/schedules/generate',               to: 'schedules#generate'
    post   '/schedules/generate_from_defaults', to: 'schedules#generate_from_defaults'
    put    '/schedules/:id',                    to: 'schedules#update'

    # Progress
    get '/progress',     to: 'progress#index'
    get '/progress/:id', to: 'progress#show'
    put '/progress/:id', to: 'progress#update'

    post '/send_reminders', to: 'reminders#send_reminders'
  end
end