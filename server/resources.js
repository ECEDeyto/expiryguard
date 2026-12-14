// The only place that says which database routine serves which URL.  GET /api/<name>, POST /api/<name>,
// PUT /api/<name>/:id, DELETE /api/<name>/:id are all handled by the same four generic routes in index.js.
//   list:   [function, ...query-string names, in the function's parameter order]
//   create: [procedure, ...body field names]   update: [procedure, ...body field names] (the :id is passed first)
//   remove: procedure
// Who may call what is decided by GRANT in db/06_security.sql, not here.
export const resources = {
  dashboard:       { list: ['fn_dashboard'] },
  categories:      { list: ['fn_list_categories'],
                     create: ['sp_category_create', 'category_name', 'moderate_days', 'high_days'],
                     update: ['sp_category_update', 'category_name', 'moderate_days', 'high_days'], remove: 'sp_category_delete' },
  products:        { list: ['fn_list_products', 'q', 'category_id', 'limit', 'offset'],
                     create: ['sp_product_create', 'category_id', 'product_name', 'unit', 'is_active'],
                     update: ['sp_product_update', 'category_id', 'product_name', 'unit', 'is_active'], remove: 'sp_product_delete' },
  batches:         { list: ['fn_list_batches', 'q', 'risk', 'category_id', 'status', 'limit', 'offset'],
                     create: ['sp_batch_create', 'product_id', 'quantity', 'date_received', 'expiry_date'],
                     update: ['sp_batch_update', 'product_id', 'quantity', 'date_received', 'expiry_date'], remove: 'sp_batch_delete' },
  fefo:            { list: ['fn_fefo_list', 'category_id', 'risk', 'limit', 'offset'] },
  alerts:          { list: ['fn_list_alerts', 'acknowledged', 'limit', 'offset'], update: ['sp_alert_acknowledge'] },
  actions:         { create: ['sp_record_action', 'batch_id', 'action_type', 'quantity', 'reason'] },
  activity:        { list: ['fn_list_activity', 'limit', 'offset'] },
  users:           { list: ['fn_list_users'],
                     create: ['sp_user_create', 'username', 'full_name', 'password', 'role'],
                     update: ['sp_user_update', 'username', 'full_name', 'password', 'role', 'status'], remove: 'sp_user_delete' },
  audit:           { list: ['fn_list_audit', 'limit', 'offset'] },
  password:        { update: ['sp_change_password', 'current_password', 'new_password'] },   // PUT /api/password/<your own user id>
  report_expiring: { list: ['fn_report_expiring', 'from', 'to', 'category_id', 'limit', 'offset'] },
  report_actions:  { list: ['fn_report_actions', 'from', 'to'] },
};
