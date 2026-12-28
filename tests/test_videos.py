import re

import pytest

from app import lessons, videos

GOOD = {"id": "abcdefghijk", "title": "t", "channel": "c", "seconds": 600, "uploaded": "2026-01-01", "language": "English", "start": 30, "why": "It shows a loop.", "warning": ""}


def test_every_lesson_has_videos_or_says_that_there_are_none():
    listing = videos.load()
    if not listing["lesson"]:
        pytest.skip("no list yet")
    ids = {x["id"] for x in lessons.load()}
    assert videos.problems(listing["lesson"], ids) == [] and set(listing["lesson"]) == ids and listing["checked"]


def test_places_in_a_video_are_written_as_the_player_shows_them():
    texts = [v[k] for videos_of in videos.load()["lesson"].values() for v in videos_of for k in ("why", "warning")]
    assert [t for t in texts if re.search(r"\d{3,} seconds", t)] == []


@pytest.mark.parametrize("change", [{"id": "short"}, {"start": 600}, {"why": ""}, {"seconds": "600"}])
def test_a_wrong_entry_is_named(change):
    assert videos.problems({"s0-01": [GOOD]}, {"s0-01"}) == []
    assert videos.problems({"s0-01": [{**GOOD, **change}]}, {"s0-01"})
    assert videos.problems({"s9-99": [GOOD]}, {"s0-01"}) and videos.problems({"s0-01": [GOOD, GOOD]}, {"s0-01"})
