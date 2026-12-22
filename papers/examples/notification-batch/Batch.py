"""A receiver-bound delivery callback, using a list in place of a mail spool."""

from collections.abc import Callable
from dataclasses import dataclass, field, replace


@dataclass
class Batch:
    recipient: str
    messages: tuple[tuple[str, str], ...]  # (message ID, topic) in one channel
    read: set[str]
    queue: str
    spool: list

    def deliver(self):
        groups = {}
        for message, topic in self.messages:
            if message not in self.read:
                groups.setdefault(topic, []).append(message)
        for group in groups.values():
            self.spool.append((self.queue, self.recipient, tuple(group)))


@dataclass
class Worker:
    queue: str
    spool: list
    pending: list[Callable[[], None]] = field(default_factory=list)

    def schedule(self, recipient, messages, read):
        batch = Batch(recipient, messages, read, self.queue, self.spool)
        self.pending.append(batch.deliver)

    def run(self):
        for callback in self.pending:
            callback()


def replay():
    messages = (("first", "tools"), ("second", "tools"))
    spool = []
    jo_read, lin_read = set(), set()
    worker = Worker("live", spool)
    worker.schedule("Jo", messages, jo_read)
    worker.schedule("Lin", messages, lin_read)
    lin_read.update(["first", "second"])
    assert not spool

    # Run the existing work using a copy configured for preview.
    preview = replace(worker, queue="preview")
    preview.run()
    assert spool == [("live", "Jo", ("first", "second"))]
    print("saved callbacks", spool)

    # Scheduling again on a preview worker creates new receivers.
    spool.clear()
    rebuilt = Worker("preview", spool)
    rebuilt.schedule("Jo", messages, jo_read)
    rebuilt.schedule("Lin", messages, lin_read)
    rebuilt.run()
    assert spool == [("preview", "Jo", ("first", "second"))]
    print("rebuilt callbacks", spool)

    spool.clear()
    split = Worker("live", spool)
    topics = (("first", "tools"), ("second", "design"))
    split.schedule("Jo", topics, jo_read)
    split.schedule("Lin", topics, lin_read)
    split.run()
    assert spool == [("live", "Jo", ("first",)), ("live", "Jo", ("second",))]
    print("different topics", spool)


if __name__ == "__main__":
    replay()
