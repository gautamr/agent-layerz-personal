ALTER TABLE app.documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY documents_access ON app.documents
  USING (
    owner_id::text = current_setting('app.user_id', true)
    OR current_setting('app.role', true) <> 'user'
  )
  WITH CHECK (owner_id::text = current_setting('app.user_id', true));
