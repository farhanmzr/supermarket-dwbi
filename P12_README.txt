P12 - Streamlit application

Extract this archive into the existing supermarket-dwbi project root.
Do not overwrite .env or existing SQL scripts. The archive has no passwords.
Copy .env.example to .env and fill the two existing schema passwords.
Run from the root with the existing .venv activated:

python -m unittest discover -s tests -p 'test_application_helpers.py' -v
python -m compileall -q application tests
python -m streamlit run application/app.py --server.address 127.0.0.1 --server.port 8501

Integration test (only when no other session edits OLTP or refreshes DW):
python tests/smoke_oracle.py --run

The integration test creates isolated records, checks CRUD and full refresh,
then removes those records and verifies restoration of the starting dataset.
Existing product and supplier ID 1 are referenced only, not edited.
If cleanup fails, do not delete the database. Review the printed test IDs.

This is a local, single-operator academic demo. CRUD changes are committed
in OLTP first; the warehouse changes only after the manual refresh button.
The app deliberately does not implement login, concurrent ETL, or SCD Type 2.
