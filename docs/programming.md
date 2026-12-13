# ExpiryGuard: Programming requirements

This file is for the programming subject only.

| Requirement | Where |
|---|---|
| Pushed to GitHub | this repository (commands are in `README.md`) |
| Responsive on phone, laptop, desktop | Bootstrap grid and `table-responsive`; navigation collapses into a menu; some columns hide on phones (`public/app.js`) |
| Create, Read, Update, Delete | Products, Stock Batches, Categories, Users (Add, Edit, Delete); Alerts (acknowledge); actions on batches |
| PostgreSQL | `db/` |
| Very clean code, no repeated code | see below |

## Why the code is short

* `server/index.js` has **four generic routes** (GET, POST, PUT, DELETE). `server/resources.js` is one table that says which function or procedure each URL calls. Adding a new table needs one line there.
* `public/app.js` has **one generic list** (search, filters, paging, CSV, buttons) and **one generic form** (add, edit, record action). Each page is only a few lines in the `VIEWS` table.
* In the database, one view (`v_batch`) is shared by every batch query and one function (`fn_risk_level`) holds the risk rule.
