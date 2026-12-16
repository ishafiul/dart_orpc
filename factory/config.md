# Factory config
Default branch: main

## Required tools
- git
- gh
- python3
- dart
- cargo
- curl

## Reviewers
| Name | Model | Runs |
|---|---|---|
| security | opus | always |
| code | sonnet | always |
| quality | sonnet | always |
| rust | opus | ^packages/rust_http/native/ |
| contract | sonnet | ^packages/dart_orpc_(annotations\|core\|contract\|client\|generator\|openapi)/ |

In the Runs column `\|` is the table escape for a plain `|`.
