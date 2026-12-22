# Repository Instructions

- This repository builds a custom Fedora Atomic image with BlueBuild; `recipes/recipe.yml` is the build source of truth.
- The image is based on `ghcr.io/ublue-os/bazzite-dx-gnome` and currently tracks the `latest` image version.
- Build and publish CI runs through `.github/workflows/build.yml` using `blue-build/github-action@v1.11`; signing requires the `SIGNING_SECRET` GitHub secret.
- Changes outside Markdown trigger the push build workflow; pull requests and the daily 06:00 UTC schedule also trigger builds.
- Put all generated reports and project documentation in `docs/`.
- Put files copied into the image under `files/`; paths there mirror their destinations below `/` in the built image.
- `files/system/` contains system files, `files/justfiles/` provides runtime `ujust` recipes, and `files/scripts/` contains scripts intended for recipe integration.
- The `justfiles` module validates files in `files/justfiles/`; the Nix recipes assume the image creates `/nix` during the build and use `ujust nix-setup` when Nix is unavailable.
- The Mudfish version is set in `recipes/recipe.yml` only; `/usr/bin/mudrun-headless` (created there) resolves the install at runtime. The `mudfish.service` unit launches the `/usr/libexec/mudfish-run.sh` wrapper, which resolves the binary via `/usr/bin`.
- The `mudfish-run.sh` wrapper enforces the launcher's Auto Connect flag (`mudrun.autoconnect on` in the state `.conf`) at every start, so the daemon connects right after its sign-in event. Boot-time sign-in needs credentials in `/etc/mudfish/credentials` (root-only, provisioned with `ujust mudfish-setup`; never commit them or bake them into the image).
- Mudfish runtime state is deliberately kept in `/var/lib/mudfish` because `/opt` is read-only at runtime; preserve the service's working directory and `/opt/mudfish/.../var` symlink arrangement, and keep the wrapper writing Auto Connect only into `/var/lib/mudfish/.conf`.
- Use the README's `rpm-ostree rebase` commands for installation and `cosign verify --key cosign.pub ghcr.io/eirikaskheim/bazzite-dx-gnome` to verify published images.
- Do not commit signing keys or generated `Containerfile`; `.gitignore` excludes `cosign.key`, `cosign.private`, and `/Containerfile`.

## Validating recipe script changes in a container

Validate build scripts locally against the base image without a full BlueBuild run. The container is disposable, so failed installs/builds do not touch the host.

1. Extract the target `script` snippet from `recipes/recipe.yml` into `/tmp/test-recipe-script.sh`:

```bash
python3 - <<'PY'
import yaml

recipe = yaml.safe_load(open("recipes/recipe.yml"))
marker = "REPLACE_WITH_UNIQUE_SNIPPET_TEXT"
for module in recipe["modules"]:
    if module.get("type") != "script":
        continue
    for snippet in module.get("snippets", []):
        if marker in snippet:
            open("/tmp/test-recipe-script.sh", "w").write(snippet)
            raise SystemExit(0)
raise SystemExit("No matching script snippet found")
PY
```

Use a unique string from the snippet you want to test as `marker`. Check the result before running:

```bash
bash -n /tmp/test-recipe-script.sh
python3 -c 'import yaml; yaml.safe_load(open("recipes/recipe.yml"))'
```

2. The container starts from the plain base image, so packages installed by earlier recipe `dnf` modules are **not** present. Prepend the relevant packages to `/tmp/test-recipe-script.sh` using the same versions/policy as the recipe:

```bash
#!/usr/bin/env bash
set -euxo pipefail
dnf install -y --setopt=install_weak_deps=False <packages-from-recipe-dnf-modules>
...
```

Do not add packages Bazzite excludes (for example `mesa-*` or `SDL2-devel`); they will cause package-resolution failures.

3. Run the script in a one-shot container of the base image from `recipes/recipe.yml`:

```bash
podman pull ghcr.io/ublue-os/bazzite-dx-gnome:latest   # optional if cached
podman run --rm --network host \
  -v /tmp/test-recipe-script.sh:/test-recipe-script.sh:ro,z \
  --entrypoint bash \
  ghcr.io/ublue-os/bazzite-dx-gnome:latest \
  /test-recipe-script.sh > /tmp/test-recipe.log 2>&1
rc=$?; echo "RC=$rc"; tail -120 /tmp/test-recipe.log
```

`:ro,z` avoids SELinux relabel issues; `--network host` lets scripts fetch sources/releases. If you need packages installed by recipe `dnf` modules, either add them to the test script as above or run the full recipe build with `bluebuild`.

When validating source builds from unmerged upstream PRs, expect build-script issues (for example malformed `meson.build` files); patch only inside the test/build script and document why. Clean up temporary files when finished:

```bash
rm -f /tmp/test-recipe-script.sh /tmp/test-recipe.log
```
