"""Summarize a bounded archive inventory without counting screening as reading."""

import argparse
import json
from pathlib import Path
import sys


STATUSES = ("body-read", "screened", "inaccessible", "pending")


def coverage(inventory):
    if not isinstance(inventory, dict):
        raise ValueError("inventory must be an object")
    snapshot = inventory.get("snapshot")
    if not isinstance(snapshot, str) or not snapshot.strip():
        raise ValueError("snapshot must name the source and reviewed bounds")
    index_complete = inventory.get("indexComplete")
    if type(index_complete) is not bool:
        raise ValueError("indexComplete must be true or false")
    expected = inventory.get("expectedCount")
    if expected is not None and (type(expected) is not int or expected < 0):
        raise ValueError("expectedCount must be a nonnegative integer or null")
    items = inventory.get("items")
    if not isinstance(items, list):
        raise ValueError("items must be an array")

    seen = set()
    counts = dict.fromkeys(STATUSES, 0)
    for item in items:
        item_id = item.get("id") if isinstance(item, dict) else None
        if not isinstance(item_id, str) or not item_id.strip():
            raise ValueError("every item needs a canonical id")
        item_id = item_id.strip()
        if item_id in seen:
            raise ValueError(f"duplicate item id: {item_id}")
        seen.add(item_id)
        status = item.get("status")
        if status not in STATUSES:
            raise ValueError(f"{item_id}: invalid status {status!r}")
        counts[status] += 1

    inventoried = len(seen)
    if expected is not None and expected < inventoried:
        raise ValueError("expectedCount is smaller than the unique inventory; reconcile the scope")
    inventory_complete = index_complete and (expected is None or expected == inventoried)
    denominator = inventoried if inventory_complete else expected
    return {
        "snapshot": snapshot,
        "inventoried": inventoried,
        "denominator": denominator,
        "missingFromInventory": None if denominator is None else denominator - inventoried,
        "inventoryComplete": inventory_complete,
        "counts": counts,
        "allBodiesRead": inventory_complete and counts["body-read"] == inventoried,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory", help="UTF-8 JSON path, or - for standard input")
    parser.add_argument("--require-complete", action="store_true", help="fail unless all bodies were read")
    args = parser.parse_args()
    try:
        raw = sys.stdin.read() if args.inventory == "-" else Path(args.inventory).read_text(encoding="utf-8-sig")
        summary = coverage(json.loads(raw))
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(summary))
    return int(args.require_complete and not summary["allBodiesRead"])


if __name__ == "__main__":
    sys.exit(main())
