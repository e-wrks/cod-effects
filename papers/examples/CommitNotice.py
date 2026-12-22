"""Replay commit callbacks using SQLite. The only delivery target is a list.

Run from the repository root with Python 3.13 and uv
    uv run --with Django==5.2.20 python papers/examples/CommitNotice.py

Without the outer block, each iteration commits before the next assignment.
With it, the inner blocks are savepoints. Rolling back the second discards
its callback while the first callback can still read the loop binding.
See https://docs.djangoproject.com/en/5.2/topics/db/transactions/#savepoints
"""

from functools import partial

import django
from django.conf import settings
from django.db import transaction

settings.configure(DATABASES={
    "default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ":memory:"}
})
django.setup()


def make_callback(send, recipient):
    return lambda: send(recipient)


def register(send, form, reject_last, rebind):
    for recipient in ("Jo", "Lin"):
        with transaction.atomic():
            if form == "helper":
                callback = make_callback(send, recipient)
            elif form == "inline":
                callback = lambda: send(recipient)
            elif form == "partial":
                callback = partial(send, recipient)
            else:
                raise ValueError(form)
            transaction.on_commit(callback)
            if reject_last and recipient == "Lin":
                transaction.set_rollback(True)
    if rebind:
        recipient = "Sam"  # No callback is registered for Sam.


def replay(form, *, batch=True, reject_last=False, rebind=False):
    sent = []
    if batch:
        with transaction.atomic():
            register(sent.append, form, reject_last, rebind)
            assert sent == []
    else:
        register(sent.append, form, reject_last, rebind)
    return sent


forms = ("helper", "inline", "partial")
print("Recipients in column order", *forms)
for name, options, expected in [
    ("commit each", {"batch": False}, (["Jo", "Lin"], ["Jo", "Lin"], ["Jo", "Lin"])),
    ("commit batch", {}, (["Jo", "Lin"], ["Lin", "Lin"], ["Jo", "Lin"])),
    ("roll back Lin", {"reject_last": True}, (["Jo"], ["Lin"], ["Jo"])),
    ("rebind to Sam", {"rebind": True}, (["Jo", "Lin"], ["Sam", "Sam"], ["Jo", "Lin"])),
]:
    actual = tuple(replay(form, **options) for form in forms)
    print(name, *actual)
    assert actual == expected


# Binding an object preserves its identity. A later edit is still observable.
record = {"name": "Jo"}
read_record = partial(dict.get, record, "name")
read_name = partial(str, record["name"])
record["name"] = "Lin"
assert (read_record(), read_name()) == ("Lin", "Jo")
