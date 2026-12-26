# Contributing

## Changes go through pull requests

`main` is protected. Every change arrives as a pull request, and it can be merged once the
**Build and test** check passes. Force pushes to `main` and deleting it are blocked.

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

Pull request titles follow the same form. Both are checked on every pull request. To have your
own commits checked as you write them, run this once:

```sh
make hooks
```

Commits made before this rule was adopted were left as they were.
