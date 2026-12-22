"""Replay commit callbacks using SQLite. The only delivery target is a list.

Run from the repository root with Python 3.13 and uv
    uv run --with Django==5.2.20 python papers/examples/CommitNotice.py

Each row prints the separate helper calls followed by the inlined version.
Without the outer block, each iteration commits before the next assignment.
With it, the inner blocks are savepoints. Rolling back the second discards
its callback while the first callback can still read the loop binding.
See https://docs.djangoproject.com/en/5.2/topics/db/transactions/#savepoints
"""

import django
from django.conf import settings
from django.db import transaction

settings.configure(DATABASES={
    "default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ":memory:"}
})
django.setup()


def register_one(send, recipient):
    transaction.on_commit(lambda: send(recipient))


def register(send, separate, reject_last):
    for recipient in (17, 42):
        with transaction.atomic():
            if separate:
                register_one(send, recipient)
            else:
                transaction.on_commit(lambda: send(recipient))
            if reject_last and recipient == 42:
                transaction.set_rollback(True)


def replay(batch, separate, reject_last):
    sent = []
    if batch:
        with transaction.atomic():
            register(sent.append, separate, reject_last)
            assert sent == []
    else:
        register(sent.append, separate, reject_last)
    return sent


for name, batch, reject_last, expected in [
    ("one commit per recipient", False, False, ([17, 42], [17, 42])),
    ("one outer commit", True, False, ([17, 42], [42, 42])),
    ("outer commit, roll back 42", True, True, ([17], [42])),
]:
    actual = tuple(replay(batch, separate, reject_last) for separate in (True, False))
    print(name, *actual)
    assert actual == expected
