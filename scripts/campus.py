"""Windows selector loop for the optional psycopg integration."""

import asyncio
import sys
import unittest


def main():
    if sys.platform == "win32":
        asyncio.set_event_loop_policy(asyncio.WindowsSelectorEventLoopPolicy())
    if "test" in sys.argv:
        suite = unittest.defaultTestLoader.discover("backend", top_level_dir=".")
        sys.exit(not unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful())
    import uvicorn

    uvicorn.run("backend.main:app", host="127.0.0.1", port=8000, loop="asyncio", access_log=False)


if __name__ == "__main__":
    main()
