-- 08_change_password.sql  (run as eg_admin; also safe to run on an existing database)
-- Lets any signed-in user change their own password. The current password must be right, and the new one needs 8+ characters.
-- The web page calls it through the generic PUT /api/password/:id route, where :id is the user's own id.
CREATE OR REPLACE PROCEDURE sp_change_password(p_id int, p_current text, p_new text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_id IS DISTINCT FROM fn_current_user_id() THEN RAISE EXCEPTION 'You can only change your own password.'; END IF;
  IF length(coalesce(p_new, '')) < 8 THEN RAISE EXCEPTION 'The new password must be at least 8 characters.'; END IF;
  UPDATE users SET password_hash = crypt(p_new, gen_salt('bf'))
  WHERE user_id = p_id AND password_hash = crypt(p_current, password_hash);
  IF NOT FOUND THEN RAISE EXCEPTION 'The current password is wrong.'; END IF;
END $$;

REVOKE EXECUTE ON PROCEDURE sp_change_password(int, text, text) FROM PUBLIC;
GRANT  EXECUTE ON PROCEDURE sp_change_password(int, text, text) TO eg_employee;   -- the owner inherits it
