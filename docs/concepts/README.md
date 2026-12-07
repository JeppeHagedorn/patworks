# Concepts: how PATworks thinks

The guides say *how* to do something. These pages say *why* PATworks works
the way it does, one idea per page, each with a short example you can run on
your own machine (a test runs every one of them on each change, and checks
what the page claims). Read them before the guides if you know chemometrics
but not PATworks, or when a result looks better than it should.

| Concept | The idea in one line |
| --- | --- |
| [Steps, fitted steps and pipelines](PIPELINES.md) | `fit` returns a new fitted object and leaves the template alone, so every fold can fit its own copy |
| [Leakage](LEAKAGE.md) | Rows that helped build a model, or choose its variables, cannot validate it |
| [The best of many is optimistic](OPTIMISM.md) | The lowest RMSECV of a search is a selection score; nested CV or a test set gives the honest number |

Each page has the same parts: the idea, an example (**See it**), what goes
wrong if you ignore it, the maths folded away, where it lives in PATworks,
and further reading.
