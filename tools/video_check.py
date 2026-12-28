"""Asks YouTube if every video in videos.toml is still there under the same title.  uv run python -m tools.video_check
It sends only the public address of each video, slowly, and stops when YouTube refuses."""
import sys
import time

import httpx

from app import videos


def main() -> int:
    listing, bad, seen = videos.load()["lesson"], 0, {}
    with httpx.Client(timeout=15) as web:
        for lesson, items in listing.items():
            for v in items:
                if v["id"] not in seen:
                    reply = web.get("https://www.youtube.com/oembed", params={"format": "json", "url": f"https://www.youtube.com/watch?v={v['id']}"})
                    if reply.status_code == 429:
                        print("YouTube asks for a pause. Try again tomorrow.")
                        return 2
                    seen[v["id"]] = reply.json() if reply.status_code == 200 else None
                    time.sleep(0.4)
                now = seen[v["id"]]
                if not now or now["title"].split() != v["title"].split():
                    bad += 1
                    print(f"{lesson} {v['id']}: " + (f"the title is now {now['title']!r}, and the course says {v['title']!r}" if now else "it is gone or not public"))
    print(f"{len(seen)} videos asked, {bad} to look at.")
    return int(bad > 0)


if __name__ == "__main__":
    sys.exit(main())
