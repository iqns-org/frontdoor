# AGENTS.md — frontdoor

frontdoor — generic HTML bastion serving the locked/unlocked home pages for
a Quadra frontdoor domain (iqns-org/frontdoor on GitHub; Docker image).

## Operate model (fleet law)

- **There is no deploy key.** You push the code; CI/CD builds via the
  Forgejo runner; GitOps deploys via Flux — `git push` is the deploy
  trigger. Nothing deploys from this box.
- All work happens via the release train, never on the dev box.