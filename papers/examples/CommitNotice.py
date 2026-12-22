"""Compare two callbacks with two bindings against two sharing one binding.

Run with Python 3.13 from the repository root
    uv run --with Django==5.2.20 python papers/examples/CommitNotice.py

SQLite controls commit timing. The only delivery target is a list.
See https://docs.djangoproject.com/en/5.2/topics/db/transactions/#savepoints
"""

import django
from django.conf import settings
from django.db import transaction

settings.configure(DATABASES={
    "default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ":memory:"}
})
django.setup()


def make_callback(send, recipient):
    return lambda: send(recipient)


def register(send, inline, reject_last=False, rebind=False):
    callbacks = []
    for recipient in ("Jo", "Lin"):
        with transaction.atomic():
            if inline:
                callback = lambda: send(recipient)
            else:
                callback = make_callback(send, recipient)
            callbacks.append(callback)
            transaction.on_commit(callback)
            if reject_last and recipient == "Lin":
                transaction.set_rollback(True)
    if rebind:
        recipient = "Sam"  # No callback is registered for Sam.
    return callbacks


def recipient_cell(callback):
    index = callback.__code__.co_freevars.index("recipient")
    return callback.__closure__[index]


def replay(inline, *, batch=True, **options):
    sent = []
    if batch:
        with transaction.atomic():
            first, second = register(sent.append, inline, **options)
            # Registration has returned. Both callbacks still exist.
            assert sent == []
            assert first is not second
            assert (recipient_cell(first) is recipient_cell(second)) == inline
    else:
        register(sent.append, inline, **options)
    return sent


print("Recipients with helper / after inlining")
for name, options, expected in [
    ("commit each", {"batch": False}, (["Jo", "Lin"], ["Jo", "Lin"])),
    ("commit batch", {}, (["Jo", "Lin"], ["Lin", "Lin"])),
    ("roll back Lin", {"reject_last": True}, (["Jo"], ["Lin"])),
    ("rebind to Sam", {"rebind": True}, (["Jo", "Lin"], ["Sam", "Sam"])),
]:
    actual = replay(False, **options), replay(True, **options)
    print(name, *actual)
    assert actual == expected
