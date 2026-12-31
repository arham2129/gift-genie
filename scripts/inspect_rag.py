import json
import sys

from app.advising import AdvisorService
from rag.index import JsonIndex, MiniLM
from rag.reader import reader


def main():
    index = JsonIndex(MiniLM())
    print(json.dumps(index.stats))
    if len(sys.argv) > 1:
        service = AdvisorService(index, reader())
        print(json.dumps(service.answer(" ".join(sys.argv[1:]), trace=True), indent=2))


if __name__ == "__main__":
    main()
