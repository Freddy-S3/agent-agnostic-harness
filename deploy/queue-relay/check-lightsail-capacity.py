#!/usr/bin/env python3
"""Check whether the queue relay account has room for one new Lightsail instance."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import subprocess
import sys


INSTANCE_CAP = 2
HOME_REGION = "us-east-1"
INVENTORY_ERRORS = (OSError, subprocess.TimeoutExpired, AttributeError, KeyError, TypeError, ValueError)


def aws_json(region, *command):
    result = subprocess.run(
        ["aws", *command, "--region", region, "--output", "json", "--no-cli-pager"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    if result.returncode:
        raise ValueError(f"{' '.join(command)} failed: {result.stderr.strip()}")
    response = json.loads(result.stdout)
    if response.get("nextPageToken") or response.get("NextToken"):
        raise ValueError(f"{' '.join(command)} returned an incomplete inventory")
    return response


def is_queue_instance(instance):
    name = instance["name"]
    return name == "queue-relay" or name.startswith("queue-relay-") or any(
        tag["key"] == "Purpose"
        and (tag["value"] == "private-queue-relay" or tag["value"].startswith("queue-relay-"))
        for tag in instance.get("tags", [])
    )


def queue_instances(region):
    try:
        instances = aws_json(region, "lightsail", "get-instances")["instances"]
        if not isinstance(instances, list):
            raise ValueError("invalid instance inventory")
        return [f"{region}/{instance['name']}" for instance in instances if is_queue_instance(instance)], None
    except INVENTORY_ERRORS as error:
        return [], f"{region}: {error}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--account-id", required=True, help="expected AWS account ID")
    args = parser.parse_args()

    try:
        account = aws_json(HOME_REGION, "sts", "get-caller-identity")["Account"]
        if account != args.account_id:
            raise ValueError("AWS CLI credentials do not match the requested account")

        regions = {region["name"] for region in aws_json(HOME_REGION, "lightsail", "get-regions")["regions"]}
        if HOME_REGION not in regions:
            raise ValueError(f"Lightsail region inventory is missing {HOME_REGION}")
    except INVENTORY_ERRORS as error:
        print(f"Provisioning blocked. Could not verify Lightsail inventory. {error}", file=sys.stderr)
        return 1

    instances = []
    errors = []
    with ThreadPoolExecutor(max_workers=6) as pool:
        for found, error in pool.map(queue_instances, sorted(regions)):
            instances.extend(found)
            if error:
                errors.append(error)

    count = len(instances)
    if count + 1 > INSTANCE_CAP:
        qualifier = "at least " if errors else ""
        print(f"Provisioning blocked. Found {qualifier}{count} queue instances with a cap of {INSTANCE_CAP}.", file=sys.stderr)
        print("\n".join(sorted(instances)), file=sys.stderr)
    if errors:
        print("Provisioning blocked. Could not verify every Lightsail region.", file=sys.stderr)
        print("\n".join(errors), file=sys.stderr)
    if errors or count + 1 > INSTANCE_CAP:
        return 1

    print(f"Found {count} queue instances. Capacity is available for one instance.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
