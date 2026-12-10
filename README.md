# Data science portfolio blog: starter

A Jekyll + [Chirpy](https://github.com/cotes2020/jekyll-theme-chirpy) site for
GitHub Pages, set up the way the runbook describes:

- **Two tracks.** Data-science write-ups and projects fill the home page, RSS
  feed and Projects tab. Everything else lives behind a Misc tab.
- **Nothing to install but Docker.** The preview runs in a read-only,
  unprivileged container that only your PC can reach.
- **A pinned, tested supply chain.** Image digests, Action commit SHAs, a
  committed lockfile, a 7-day cooldown on new gems, and CI checks before
  every deploy.

It ships with placeholders for three projects with two posts each, one misc
project, an About page and a colophon post. Every placeholder starts with
`TODO:`, so searching for TODO finds them all.

## First run (about 15 minutes)

You need Docker Engine with the Compose plugin, Git and VS Code.

1. **Name it.** Rename this folder to `<your-github-username>.github.io`.
   On GitHub, create an **empty public** repository with exactly that name
   (no README, no license).

2. **Make it yours.** In VS Code press `Ctrl+Shift+F` and replace:

   | Find | Replace with |
   | --- | --- |
   | `your-username` | your GitHub username |
   | `Your Name` | your name |
   | `you@example.com` | your contact email |
   | `your-handle` | your LinkedIn handle |

   Then set `timezone:` near the top of `_config.yml` (for example
   `Asia/Jakarta`).

3. **Check the image digests.** `Dockerfile` and `Dockerfile.tools` pin each
   base image by digest, copied from the official Docker library's records on
   9 Dec 2026. Confirm them yourself:

   ```bash
   docker buildx imagetools inspect ruby:3.4.13-slim-trixie | grep Digest
   ```

   A newer digest just means the image was rebuilt since; either works, and
   Dependabot will propose the newest one.

4. **Build locally.** From this folder:

   ```bash
   chmod +x scripts/*.sh tools/*.sh                          # if unzipping dropped the bits
   printf "UID=%s\nGID=%s\n" "$(id -u)" "$(id -g)" > .env    # your user ids, gitignored
   scripts/update-lock.sh                                    # creates Gemfile.lock (7-day cooldown)
   docker compose build                                      # the site image
   docker compose --profile tools build                      # lint and spellcheck images
   ```

5. **Preview.** In VS Code press `Ctrl+Shift+B` (task **Preview site**), or run
   `docker compose up jekyll`, then open <http://localhost:4000>. Saving a file
   reloads the page.

6. **Push.**

   ```bash
   git init -b main
   git add .                                   # Gemfile.lock included, .env excluded
   git commit -m "Start blog from starter"
   git remote add origin git@github.com:<your-github-username>/<your-github-username>.github.io.git
   git push -u origin main
   ```

7. **Turn on GitHub Pages and the safety settings** (repository Settings):

   - [ ] Pages → Build and deployment → Source: **GitHub Actions**
   - [ ] Pages → **Enforce HTTPS**
   - [ ] Actions → General → Workflow permissions: **Read repository contents**;
         untick "Allow GitHub Actions to create and approve pull requests";
         if offered, require Actions to be pinned to a full-length commit SHA
   - [ ] Rules → Rulesets: block force pushes and deletion of `main`
   - [ ] Code security: Dependabot alerts, Dependabot security updates,
         secret scanning and push protection
   - [ ] Your account: a passkey or two-factor authentication

   Then watch the **Actions** tab: when the run is green, the site is live at
   `https://<your-github-username>.github.io`.

## Where your content goes

| You have | Put it in | Notes |
| --- | --- | --- |
| A post about a DS project | `_posts/YYYY-MM-DD-slug.md` | Keep the front matter; `project:` must match a project's `project_id` |
| Its figures | `assets/img/posts/<slug>/` | Embed with a leading slash: `![Alt text](/assets/img/posts/<slug>/fig.png)` |
| Its references (BibTeX) | `_bibliography/<slug>.bib` | See [Citations](#citations-from-bib-files) below |
| A DS project | `_projects/<id>.md` | The 20-second pitch; its posts are listed underneath automatically |
| A non-DS project | `_misc/<id>.md` (`kind: project`) | Never on the home page or RSS |
| Docs for it | `_misc/<id>/<slug>.md` (`kind: doc`) | Listed on that misc project's page |
| Your résumé | `assets/resume/resume.pdf` | Then un-comment the link at the bottom of `_tabs/about.md` |

Each placeholder file explains what to replace. To start fresh instead,
delete the placeholders and scaffold new files, either with the VS Code task
**New: project, post or doc** or from a terminal:

```bash
scripts/new.sh ds-project   "Churn Prediction"
scripts/new.sh ds-post      "Feature engineering for churn" churn-prediction
scripts/new.sh misc-project "Home Lab"
scripts/new.sh misc-doc     "Backup setup" home-lab
```

Leave `image:` and `cover:` empty until the file exists: a path to a missing
file fails the link check in CI.

## Citations from .bib files

Citations use the [jekyll-scholar](https://rubygems.org/gems/jekyll-scholar)
plugin. Give each post that cites anything its own BibTeX file in
`_bibliography/`, named after the post's slug:

```text
_bibliography/churn-feature-engineering.bib   ->   _posts/2026-01-10-churn-feature-engineering.md
```

In the post, cite by BibTeX key, then list the references at the end:

```markdown
Gradient-boosted trees {% cite chen2016 --file churn-feature-engineering %}
explained with SHAP values {% cite lundberg2017 --file churn-feature-engineering %}.

## References

{% bibliography --file churn-feature-engineering --cited %}
```

- `--file` names the .bib file (the `.bib` is optional). `--cited` lists only
  the entries this post actually cites, not the whole file.
- Several keys at once: `{% cite chen2016 lundberg2017 --file <slug> %}`.
  A page number: add `--locator 12`.
- Prefer one shared file? Put entries in `_bibliography/references.bib` and
  leave out `--file` everywhere.
- Citation style: `scholar: style:` in `_config.yml` takes any CSL style id
  (`apa`, `ieee`, `nature`, `chicago-author-date`, ...).
- A key that isn't in the file shows as "(missing reference)" in the post; a
  .bib file that doesn't exist stops the build with an error naming it.
- `_bibliography/` is never published and isn't spellchecked.
- If an edit to a .bib file doesn't show in the preview, restart it.

**Already created `Gemfile.lock` before this plugin was added?** Lock just the
new gem, then rebuild the image:

```bash
scripts/update-lock.sh --sync
docker compose build jekyll
```

## Everyday workflow

1. Write, with **Preview site** running.
2. Run the task **Check: lint and spellcheck** (and, for big changes,
   **Check: production build and link check**).
3. Commit and push from a terminal. CI lints, audits, builds and link-checks,
   and deploys only if everything passes.

## Monthly upkeep (about 10 minutes)

- Merge Dependabot pull requests whose checks are green. Read the release
  notes of any major-version bump first.
- Check <https://www.ruby-lang.org/en/news/> for a new 3.4.x release. If there is
  one, update both `FROM` lines in `Dockerfile` and `.ruby-version` (or merge
  Dependabot's PR and edit `.ruby-version`), then run `scripts/update-lock.sh`
  and `docker compose build --pull --no-cache jekyll`.
- Run `scripts/check-container.sh blog-jekyll:local`: every line should be clean.

## Later: comments and analytics

Both are off until you set them up, so the site works without them.

- **Comments (giscus):** enable Discussions on the repo, install the giscus
  app on this repository only at <https://giscus.app>, then fill in
  `comments.provider: giscus` and the `giscus:` ids in `_config.yml`.
- **Analytics (GoatCounter):** create a site at <https://www.goatcounter.com>
  and put its code in `analytics.goatcounter.id` in `_config.yml`.

Add a line to the colophon post when you turn either on.

## Optional: a VS Code dev container

The preview above is the safer setup: Jekyll runs in a container with no
link back to VS Code or your Git credentials. If you want a terminal with Ruby
inside a container anyway:

1. Copy `extras/devcontainer/devcontainer.json` to `.devcontainer/devcontainer.json`.
2. Add these to your VS Code **User** settings (not the repo's):

   ```json
   "dev.containers.gitCredentialHelperConfigLocation": "none",
   "dev.containers.copyGitConfig": false,
   "dev.containers.dockerCredentialHelper": false,
   "dev.containers.defaultExtensions": [],
   "remote.localPortHost": "localhost"
   ```

3. Close every VS Code window and start it without your SSH agent:
   `SSH_AUTH_SOCK= code .`
4. Run **Dev Containers: Reopen in Container**, then `./tools/run.sh` in its
   terminal. Keep committing and pushing from a terminal on your PC.

## What's where

```text
_posts/            DS write-ups (each names its project:)
_projects/         one file per DS project
_misc/             side projects and their docs
_bibliography/     BibTeX files for citations (one per post, or references.bib)
_tabs/             sidebar pages: Projects, Categories, Tags, Archives, About, Misc
_layouts/          project.html, misc-project.html
assets/img/        one folder per post, project and misc project
scripts/           new.sh, update-lock.sh, check-container.sh
tools/             Chirpy's run.sh and test.sh (used inside containers)
.github/           CI workflow and Dependabot settings
extras/            the optional dev container
Dockerfile, Dockerfile.tools, docker-compose.yml, Gemfile, .ruby-version
```

## License

The starter files come from
[cotes2020/chirpy-starter](https://github.com/cotes2020/chirpy-starter) under
the MIT license in `LICENSE`. Decide separately how you want to license your
own posts.
