# Objects Are a Poor Man’s Closures

**CoD² working paper · Early draft**

## Abstract

When a class changes rooms, who needs to know? A timetable coordinator can answer that question without deciding which object owns a notification method or how long a call stays on the stack. A session, an enrolment and a person each have a history that can span many executions of the rule.

We propose that a CoD² author should be able to close a rule over the people and relationships that give it meaning. The author decides whom a reference denotes and when it is resolved. A translation to CoD¹ must justify how its objects preserve those decisions. One room change shows why preserving today’s list of recipients is insufficient.

## Whose method is a room change?

> For every room change in the autumn programme, notify everyone enrolled in that session when the change is approved. Always include Mira. Send each person one notice per change.

Enrolment is many-to-many. A person can attend several sessions, and each session can have many people. A room change affects a person through an enrolment, and a change in enrolment affects which future notices that person receives. Mira has a second reason to hear about every change, including sessions she never attends.

Suppose we put the rule on `Session`. We must still find which programmes have this policy and whom they name. Put it on `Person` and we must still find the changes that concern each person. A policy object could hold both references. That is a reasonable implementation. Choosing it tells us nothing yet about whether someone who enrols tomorrow should hear about a change approved today.

The useful unit for the author is the rule that relates these objects. **Which call is still running tells us very little about which relationships still matter.** A student enrolled at approval is owed a notice even if she leaves before delivery. Approval must precede delivery, yet the call that records approval can return long before the delivery process starts. A lexical scope tells us where a program name is visible, and an activation lasts for one execution. Neither determines when an enrolment counts. [CoD terminology](https://github.com/e-wrks/cod-lang/blob/main/docs/Glossary.md#lexical-scope)

## What does the rule close over?

At adoption the author chooses the autumn programme and Mira. The resulting rule needs just one argument, an approved change `c` in that programme. Its result is a set of people.

```text
recipients(c) = enrolled(session(c), approvalTime(c)) ∪ {Mira}
```

The two sides of the union make equally important promises.

- **Everyone enrolled** names a set by a condition. The rule keeps the condition. Each approval determines its members. Freezing the roster when the rule is written would exclude later students.
- **Mira** names a particular person. The rule keeps her identity. Looking up whoever coordinates the programme at approval would silently turn a person into a role.

A person can qualify both ways. The union compares people by identity, so Mira gets one notice even when she is enrolled. A second approved change gives her a second notice. The scope of “once” matters too.

This is the point of a [closure](https://github.com/e-wrks/cod-lang/blob/main/docs/Glossary.md#closure) in the proposed authoring language. The rule carries its chosen programme, its named person and its way of finding the affected group into each later use. To cover the spring programme as well, the author can bind the same formula to spring and its named contact. Neither `Person` nor `Session` needs a new method. The implementation must still explain how it resolves each dependency.

## One change, three possible rosters

When the rule is adopted, only Jo is enrolled and Mira is the coordinator. Before approval, Lin joins and Mira hands coordination to Sam. After approval, Jo leaves. Delivery runs the next morning.

| Implementation choice | People selected for this change |
| --- | --- |
| Read enrolment at approval and include Mira | **Jo, Lin, Mira** |
| Freeze enrolment at adoption | Jo, Mira |
| Read enrolment at delivery | Lin, Mira |
| Follow the coordinator role at approval | Jo, Lin, Sam |

All four implementations could have agreed on the day the rule was written. Which subsequent events should change the answer? Move Lin’s enrolment past approval and she drops out. Move the handover to Sam past approval and the answer must stay the same.

## Where OO encapsulation earns its place

The [CoD¹ paper](ClosuresAreAPoorMansObjects.md) begins once the recipients are known. At that point, storing their identities in notices makes the handoff to delivery easy to inspect. Another implementation could keep the approval and query a versioned enrolment history. The latter requires enough history to recover the same membership after corrections. An unversioned current roster loses that information.

The [CoD² research plan](https://github.com/e-wrks/cod-lang/blob/main/design/ComprehendOnDemand.md#先证明消解闭包保留了什么) asks a translation to account for each free binding, its read time and its lifetime. Here an independent checker would need to establish, for each approved change, that the implementation requests one notice for each person in the union and none for anyone else. Two stored records for one person must still yield one request. Transport and eventual receipt are separate questions.

## Conclusion

The [two halves of the old exchange](https://people.csail.mit.edu/gregs/ll1-discuss-archive-html/msg03277.html) answer different questions. The business author needs to express who can be affected, through which relationships and as of when. The execution engineer needs objects with explicit storage, ownership and access. CoD² would put OO encapsulation at that engineering layer while keeping business identities and relationships visible to the author.

This is a design argument and a worked counterexample. A formal rule language, a translation and an independent preservation proof remain open. [CoD charter](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#2-领域语义是一等对象)
