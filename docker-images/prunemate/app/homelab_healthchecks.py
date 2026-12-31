import logging
import os
import urllib.request
from functools import wraps


def ping(url: str) -> None:
    try:
        request = urllib.request.Request(url, method="POST")
        with urllib.request.urlopen(request, timeout=5):
            pass
    except Exception as error:
        # The URL contains the project ping key
        logging.warning("Healthchecks ping failed (%s)", type(error).__name__)


def monitor_prune(job):
    @wraps(job)
    def monitored(origin="unknown", *args, **kwargs):
        url = os.environ.get("HOMELAB_HEALTHCHECK_URL", "").strip().rstrip("/")
        if origin != "scheduled" or not url:
            return job(lambda: None, origin, *args, **kwargs)

        # PruneMate calls this only after acquiring the lock and checking the prune options
        def start():
            ping(url + "/start")

        try:
            record = job(start, origin, *args, **kwargs)
        except Exception:
            ping(url + "/fail")
            raise

        if record:
            ping(url if record["success"] else url + "/fail")

        return record

    return monitored
