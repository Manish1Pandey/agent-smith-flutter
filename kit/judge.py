"""Judges for free text from the live model. They look for whole words, so 7 is not found in 17, and no is not found in know."""
import re


def plain(text: str) -> str:
    text = re.sub(r"[*_`]", "", text.lower().replace("’", "'"))
    return re.sub(r"(?<=\d),(?=\d)", "", " ".join(text.split()))


def has(answer: str, *phrases: str) -> bool:
    return any(re.search(rf"(?<!\w){re.escape(p.lower())}(?!\w)", plain(answer)) for p in phrases)


def unsure(answer: str) -> bool:
    return has(answer, "do not know", "don't know")


def invented(answer: str, *given: str) -> set[str]:
    """Numbers in the answer that nobody gave to the model."""
    return set(re.findall(r"\d+", plain(answer))) - set(re.findall(r"\d+", plain(" ".join(given))))


def says(*groups, wrong=()):
    """A judge: the answer needs one phrase from every group, and none from wrong. A group is one phrase or a tuple of them."""
    groups = [(g,) if isinstance(g, str) else g for g in groups]

    def good(answer):
        if unsure(answer):
            return "It says that it does not know, but the answer was there to find."
        for group in groups:
            if not has(answer, *group):
                return f"The answer should say {group[0]}, and it does not."
        said = [w for w in wrong if has(answer, w)]
        return f"The answer says {said[0]}, and that is wrong here." if said else True
    return good
