# Effects and composition in CoD

What does an operation keep from its construction, what does its caller supply, and what can another author add without changing it?

1. [Closures Are a Poor Man’s Objects](papers/ClosuresAreAPoorMansObjects.md) asks why CoD¹ allows a library to forward a `here` body and call it twice, yet forbids keeping it after its supplier returns. A ticket costs 203. Did the rate change, did the operator change the fee, or did the system apply the same adjustment twice? [Where OOP, OsOP and COP meet](papers/ClosuresAreAPoorMansObjects.md#where-oop-osop-and-cop-meet)
2. [Effectful Lambda — The Ultimate Union of Values, Invaluables, and Effects](papers/EffectfulLambda.md) asks [why change presupposes identity](papers/EffectfulLambda.md#what-makes-an-entity-an-invaluable) and [what makes two identical requests end different games](papers/EffectfulLambda.md#one-operation-two-live-destinations). A CoD far return shows how a rule people agree on determines which caller receives the answer and what happens if cleanup fails.
3. [The Marginal Cost of Composition](papers/MarginalCostOfComposition.md) derives how much routing code changes when operations and enclosing scopes evolve independently.
4. [Algebraic Effects Is All You Need — Software Defined HLVMs](papers/AlgebraicEffectsIsAllYouNeed.md) asks when a prebuilt interpreter can run a new program supplied as a typed graph. A [fare experiment](papers/AlgebraicEffectsIsAllYouNeed.md#one-mutation-three-answers) shows which choices survive the builder.
5. [Composable Parsing in CoD](papers/ComposableParsing.md) asks what the grammar author writes and what the parser must remember. A [misplaced cut](papers/ComposableParsing.md#when-should-retry-stop) hides a payload error. A [missing delimiter](papers/ComposableParsing.md#what-does-the-loop-cost) leaves one name reachable in a result region that still holds 12 MB.
6. [OsOP & COP](papers/OsOP.md) reads [two lines of CoD](papers/OsOP.md#a-joint-venture-with-a-return-customer) twice. **Objects-Oriented Programming** asks who supplies the joint behavior of two readers. **Capability-Oriented Programming** asks what their result promises when a third reader arrives. The [paired experiment](papers/OsOP.md#when-the-right-type-makes-the-wrong-call) catches a wrong retry even when the result and cursor agree. [They have the authority. We have the `knowhow`.](papers/OsOP.md#will-the-real-cop-please-stand-up)

**CoD² placeholder** · [Objects Are a Poor Man’s Closures](papers/ObjectsAreAPoorMansClosures.md) asks which implementation choices a domain author can leave to a verified translation.

## Companion programs

The [action composition example](applications/monad/README.md) compares a [client](applications/monad/shipping.cod) of the [bundled monad library](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/booter/library/monad/__modu__.cod) with an [explicit-call implementation](applications/monad/__main__.cod). The examples use the same domain operations. The [protocol](applications/monad/protocol.md) explains what the traces establish about sequencing, mapping and short-circuiting, and what remains to test across separately compiled modules.

The [tile inspection comparison](papers/examples/ComposedTileReport.md) and [scoped audit](papers/examples/ScopedTileAudit.md) accompany the [Haskell program](papers/examples/ThreeBusinessTransformers.hs). The [domain-operation guide](docs/BuildingReusableDomainOperations.md) and [effect-composition guide](docs/ScopedEffectComposition.md) work through application use.

See the [language specification](https://github.com/e-wrks/cod-lang) for settled language rules.

For working papers, the abstract states the programming-language question, the proposed answer and what the paper shows. The conclusion states the guarantee or design choice that follows, its conditions, and what remains open.

Propose changes and record user decisions in this repository’s [issues](https://github.com/e-wrks/cod-effects/issues) and [pull requests](https://github.com/e-wrks/cod-effects/pulls).
