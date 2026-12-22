# Objects Are a Poor Man’s Closures

**CoD² working paper · Placeholder**

## Proposed argument

“Honor the tariff I selected, including later corrections.” Why should the person writing that rule have to design a catalog, choose a receiver layout or allocate a region?

This paper will argue for keeping OO encapsulation in the engineering of machine execution. At the level of business intent, the author should be able to close a rule over the selected tariff and compose it with a search. The author still decides which corrections count. A translation to CoD¹ would have to explain how its objects, operations and dynamic bindings preserve that decision.

## First case to settle

Use the [shared tariff and its private duplicate](ClosuresAreAPoorMansObjects.md#the-next-caller-really-does-arrive-tomorrow). Both initially admit a fare of 80. After a correction from 100 to 70, only the shared tariff rejects it. What evidence would let an independent checker reject the duplicate before either program runs?

The [CoD² research plan](https://github.com/e-wrks/cod-lang/blob/main/design/ComprehendOnDemand.md#先证明消解闭包保留了什么) calls for an account of each free binding, its read time and its lifetime. A formal statement of the rule, the translation and a checkable preservation argument remain open.
