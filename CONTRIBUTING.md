# Contributing

## Changes go through pull requests

`main` is protected. Every change arrives as a pull request, and it can be merged once the
**Build and test** and **Commit messages** checks pass. Force pushes to `main` and deleting it are blocked.

Pull requests are **squashed** when merged: each becomes one commit on `main`, with the pull
request's title as its subject and its description as its body. Merge commits and rebase
merges are turned off, so the history of `main` is a straight line.

## Commit messages

Commits follow [Conventional Commits](https://www.conventionalcommits.org):

```
type(optional scope): description
```

| Type | For |
| --- | --- |
| `feat` | Something new that a person using the saver would notice |
| `fix` | A bug fix |
| `perf` | A change that only makes it faster or lighter |
| `refactor` | A change to the code that doesn't change what it does |
| `docs` | Documentation only |
| `test` | Tests only |
| `build` | The Xcode project, Makefile or dependencies |
| `ci` | GitHub Actions |
| `chore` | Anything else that doesn't touch the code people run |
| `revert` | Undoing an earlier commit |

For example: `fix(renderer): keep the glow when the window is resized`.

The description doesn't end with a full stop, and the line is at most 72 characters. Put `!`
before the colon for a breaking change, such as one that makes saved settings unreadable.

Pull request titles follow the same form, and matter most: the title is what ends up on
`main`. Both are checked on every pull request. To have your
own commits checked as you write them, run this once:

```sh
make hooks
```

Commits made before this rule was adopted were left as they were.
