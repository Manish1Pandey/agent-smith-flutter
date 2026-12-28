"""Twelve notes from the logbook of an invented shop, and 22 questions with known answers. Used by the search lessons.

Each question names the note that answers it, and the words that a piece of text needs to answer it: all of them, in one piece.
"""

NOTES = {
    "note-01": "The courier rang twice and left a card. The parcel for bill 4816 went back to the shop. It was sent again on Friday and the neighbour took it.",
    "note-02": "The glass was in pieces when she opened the box. We sent a new shade for bill 4861 the same day. She kept the old foot and the cable.",
    "note-03": "He paid by card and then by UPI for bill 4186. We gave the second payment back after four days. He was friendly about it and said thanks.",
    "note-04": "She wanted a paper shade in place of a glass one. We changed it on bill 4681 before packing. The price stayed the same.",
    "note-05": "The switch did nothing when he pressed it. We looked at the lamp from bill 4168 and found a loose wire. The work was free because the lamp was new.",
    "note-06": "The firm needs its tax number on the paper. We wrote bill 4618 again with the right name. They asked for a copy by email as well.",
    "note-07": "The van was full, so the sofa on bill 4826 left a day later. Two people carried it to the third floor. There is no lift in the house.",
    "note-08": "She changed her mind after a week. The lamp from bill 4862 came back clean and with the receipt. We paid the money back in cash.",
    "note-09": "He moved to another town before the parcel left. We wrote the new address on bill 4286 by hand. It arrived without trouble.",
    "note-10": "The bulb was too strong and the shade turned brown. We told the buyer on bill 4268 to use one of 9 watts. She will bring the shade in next month.",
    "note-11": "The colour looked different at home than on the website. The green lamp on bill 4628 was swapped for a blue one. He paid 100 rupees more.",
    "note-12": "It was a present for her brother. We packed the lamp on bill 4682 in red paper and put a card inside. She picked it up herself.",
}

# kind, question, note, words that the piece must contain
_ROWS = [
    ("number", "What happened with bill 4816?", "note-01", ["4816", "sent again"]),
    ("number", "What happened with bill 4861?", "note-02", ["4861", "new shade"]),
    ("number", "What happened with bill 4186?", "note-03", ["4186", "second payment back"]),
    ("number", "What happened with bill 4681?", "note-04", ["4681", "paper shade"]),
    ("number", "What happened with bill 4168?", "note-05", ["4168", "loose wire"]),
    ("number", "What happened with bill 4618?", "note-06", ["4618", "right name"]),
    ("number", "What happened with bill 4826?", "note-07", ["4826", "a day later"]),
    ("number", "What happened with bill 4862?", "note-08", ["4862", "money back"]),
    ("number", "What happened with bill 4286?", "note-09", ["4286", "new address"]),
    ("number", "What happened with bill 4268?", "note-10", ["4268", "9 watts"]),
    ("number", "What happened with bill 4628?", "note-11", ["4628", "blue"]),
    ("number", "What happened with bill 4682?", "note-12", ["4682", "red paper"]),
    ("meaning", "Who was charged two times?", "note-03", ["4186", "UPI"]),
    ("meaning", "Which delivery failed because nobody was home?", "note-01", ["4816", "went back"]),
    ("meaning", "Which item was broken on arrival?", "note-02", ["4861", "in pieces"]),
    ("meaning", "Which customer got a refund for a return?", "note-08", ["4862", "money back"]),
    ("meaning", "Which lamp needed a repair?", "note-05", ["4168", "loose wire"]),
    ("meaning", "Who had the wrong wattage?", "note-10", ["4268", "9 watts"]),
    ("meaning", "Which order was a gift?", "note-12", ["4682", "present"]),
    ("meaning", "Which buyer has a new home?", "note-09", ["4286", "new address"]),
    ("meaning", "Who needed a corrected invoice?", "note-06", ["4618", "right name"]),
    ("meaning", "Which heavy furniture was brought upstairs?", "note-07", ["4826", "third floor"]),
]
QUESTIONS = [{"kind": kind, "question": question, "note": note, "needs": needs} for kind, question, note, needs in _ROWS]
