# Effects and composition in CoD

What does an operation keep from its construction, what does its caller supply, and what can another author add without changing it?

1. [Composing Operations with Different Lifetimes](papers/ComposingAcrossLifetimes.md) follows a fare cap through a snapshot, a live receiver and an invocation-time policy.
2. [Effectful Lambda](papers/EffectfulLambda.md) asks what a freight or audit author has to write when one library supplies sequencing.
3. [The Marginal Cost of Composition](papers/MarginalCostOfComposition.md) compares the edits needed to add a detector and route observations to a shadow destination.
4. [Software Defined HLVMs](papers/AlgebraicEffectsIsAllYouNeed.md) asks when a prebuilt reader can execute a new program expressed in an existing domain vocabulary.

## Companion programs

The [shipment example](applications/monad/README.md) runs a [client](applications/monad/shipping.cod) of the [bundled monad library](https://github.com/e-wrks/cod-seed/blob/b8e32bded808f9b383863e0a1a3b2fe472ecd216/booter/library/monad/__modu__.cod) and includes a separately runnable [ordinary CoD comparator](applications/monad/__main__.cod). Its README gives the command and expected observations. The [protocol](applications/monad/protocol.md) distinguishes the comparator from the proposed action interface and describes the independent-reader experiment.

The [tile inspection comparison](papers/examples/ComposedTileReport.md) and [scoped audit](papers/examples/ScopedTileAudit.md) accompany the [Haskell program](papers/examples/ThreeBusinessTransformers.hs). The [domain-operation guide](docs/BuildingReusableDomainOperations.md) and [effect-composition guide](docs/ScopedEffectComposition.md) work through application use.

See the [language specification](https://github.com/e-wrks/cod-lang) for settled language rules.

For working papers, the abstract states the programming-language question, the proposed answer and what the paper shows. The conclusion states the guarantee or design choice that follows, its conditions, and what remains open.

Propose changes and record user decisions in this repository’s [issues](https://github.com/e-wrks/cod-effects/issues) and [pull requests](https://github.com/e-wrks/cod-effects/pulls).
