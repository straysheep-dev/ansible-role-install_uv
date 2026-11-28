install_uv
==========

![molecule workflow](https://github.com/straysheep-dev/ansible-role-install_uv/actions/workflows/molecule.yml/badge.svg) ![ansible-lint workflow](https://github.com/straysheep-dev/ansible-role-install_uv/actions/workflows/ansible-lint.yml/badge.svg)

Installs [uv](https://github.com/astral-sh/uv) from its GitHub release on Linux (`x86_64`, `aarch64`). Installs a pinned release by default, or the newest with `uv_version: latest` ([Latest mode](#latest-mode)).

Before anything is extracted, the archive must pass two checks:

1. Its sha256 (`get_url` refuses a mismatch): pinned in defaults, or from GitHub's release metadata in latest mode.
2. Its [GitHub Artifact Attestation](https://docs.github.com/en/actions/concepts/security/artifact-attestations), via `gh attestation verify --bundle`. This proves it was built by `astral-sh/uv`'s release workflow, and needs no GitHub login ([Trust model](#trust-model)).

> [!NOTE]
> 1. To initialize submodules in this role, do: `git submodule update --init --recursive`
> 2. To update submodules, do: `git submodule update --remote --recursive`, see [straysheep.dev/resources/#git](https://straysheep.dev/resources/#git)

> [!IMPORTANT]
> **Git Submodules & CI**: The dockerfiles for molecule tests are maintained in a [monorepo](https://github.com/straysheep-dev/docker-configs) as submodules for maintainability / repeatability across all roles. Because of this, the CI workflow requires `actions/checkout` to have `submodules: 'recursive'`.

> [!TIP]
> For local development, symlink your `<namespace>.<role_name>` to a path Ansible expects roles under. This is the alternative to a relative path in `molecule/converge.yml`.
>
> ```bash
> ln -s ~/src/ansible-role-install_uv ~/.ansible/roles/straysheep_dev.install_uv
> ```

Requirements
------------

- `gh`, installed by the [`install_gh`](https://github.com/straysheep-dev/ansible-role-install_gh).
- `tar` and `gzip`.
- Outbound HTTPS to `github.com`, to Sigstore's trusted-root distribution, and in latest mode to `api.github.com` (unauthenticated: 60 requests an hour per source IP, two per run). Air-gapped hosts are not supported yet.
- Linux, glibc builds only.

Role Variables
--------------

Defined in `defaults/main.yml`, with the same comments:

```yaml
uv_version: "0.13.8"           # release tag with no leading "v" (1.2.3), or "latest"
uv_attestation_id: "66798294"  # pinned mode: ID in the release's attestation link (.../attestations/<id>)
uv_sha256:                     # pinned mode: archive sha256 per ansible_facts['architecture']
  x86_64: "5acfd9177cfecf0bf87578f059728215ccc884388988f55f7a65041b57387d91"
  aarch64: "74f2f5c6024d397481db228db8fc25eed420db192243f88438c118e7e013e585"
uv_repo: "astral-sh/uv"                                              # repo the attestation must name
uv_signer_workflow: "astral-sh/uv/.github/workflows/release.yml"     # workflow that must have signed it
uv_install_dir: "/usr/local/bin"
uv_binaries: [uv, uvx]         # installed root:root 0755
```

The first three change together, only after a release is verified ([bump script](#updating-the-pinned-version)). In latest mode `uv_attestation_id` and `uv_sha256` are ignored. A wrong attestation ID can't make a bad archive pass, verification just fails. Internal constants are in `vars/main.yml`.

Trust model
-----------

| Step | Protects against | Source |
|------|------------------|--------|
| `gh` from `install_gh` | A tampered verifier | GPG key fingerprints checked before the repo is trusted |
| Pinned `uv_sha256` | The archive changing after review | Operator review at bump time |
| `gh attestation verify --bundle` | A file not built by the pinned repo and workflow, or tampered after build | Sigstore signature chain, pinned repo and workflow |

- **Bundle:** evidence, not a trust anchor. The wrong bundle makes verification fail, never pass.
- **Credentials:** `gh` runs without needing to be logged in to GitHub.
- **Still moves:** Sigstore's trusted root, which `gh` fetches on each verification. (can be saved offline for air-gapped systems)
- **Scope:** an attestation proves origin, not that a release is good. A compromised `release.yml` would pass.

### Latest mode

`uv_version: latest` pins only the signer; this is a similar trust model to using GPG keys to validate release files. You're trusting the project and those with access to the keys. If a key or in this case, a workflow, is compromised, this would not guard against that. Pinning to a release version that's a week old is ideal to avoid potential supply chain issues.


Updating the pinned version
---------------------------

```bash
# Needs curl, gh and sha256sum. Run on a machine you trust.
./files/bump-version.sh <uv-version> <attestation-id>
```

Dependencies
------------

`straysheep_dev.install_gh` (in `meta/main.yml`). It must be resolvable from the roles path. `molecule/default/requirements.yml` fetches it for the test scenario.

Example Playbook
----------------

```yml
- name: "Install uv"
  hosts: all
  roles:
    - role: straysheep_dev.install_uv
      vars:
        uv_version: "1.2.3"
        uv_attestation_id: "12345678"
        uv_sha256:
          x86_64: "<64 hex characters from bump-version.sh>"
          aarch64: "<64 hex characters from bump-version.sh>"
```

For the newest release instead (see [Latest mode](#latest-mode)), set `uv_version: latest` and omit the other three.

License
-------

[MIT](./LICENSE)

Author Information
------------------

[straysheep-dev/ansible-configs](https://github.com/straysheep-dev/ansible-configs)

> [!NOTE]
> Assisted-by: Claude:claude-sonnet-5-5
