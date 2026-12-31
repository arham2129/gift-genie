# Contributing

Use Flutter 3.29.3 and Python 3.12 in a virtual environment. Install `requirements/dev.txt` and run `flutter pub get`. Follow [the design guide](DESIGN.md) and [data review rules](docs/public-guide.md). Use invented records in tests. Preserve the university provider boundary.

Run the commands in [CI](.github/workflows/ci.yml). The standalone suite is `python -m pytest -W error tests`. Only run backend tests with DATABASE_URL pointing at a disposable PostgreSQL database with pgvector. Tests create tables and write records.

Check `git diff --cached` and review all outgoing commits for private data, machine paths and licensing. Include the question, expected behavior and test command in your pull request. Never attach real student records.
