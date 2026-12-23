# pg_dump adds COMMENT ON EXTENSION vector, which requires owning the extension.
# The application role is not a superuser, so loading db/structure.sql into the
# test database fails on that statement. Dumping without comments keeps the
# structure loadable; the extension itself is provisioned by the database init
# scripts (see docker/postgres/init).
ActiveSupport.on_load(:active_record) do
  ActiveRecord::Tasks::DatabaseTasks.structure_dump_flags = [ "--no-comments" ]
end
