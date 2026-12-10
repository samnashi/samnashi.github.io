#!/usr/bin/env bash
# scripts/new.sh — scaffold a new project, post or doc with correct front matter.
#
#   scripts/new.sh ds-project   "Churn Prediction"
#   scripts/new.sh ds-post      "Feature engineering for churn" churn-prediction
#   scripts/new.sh misc-project "Home Lab"
#   scripts/new.sh misc-doc     "Backup setup" home-lab
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '4,7p' "$0" | sed 's/^# *//'; exit 1; }

kind="${1:-}"; title="${2:-}"; parent="${3:-}"
[ -n "$kind" ] && [ -n "$title" ] || usage

slug="$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')"
[ -n "$slug" ] || { echo "Title must contain letters or digits." >&2; exit 1; }

# YAML single-quoted string: a ' inside the title is written as ''.
yaml_title="'${title//\'/\'\'}'"
today="$(date +%F)"
offset="$(date +%z)"   # your computer's time zone, e.g. +0700

need_parent() {  # $1 = folder the parent project must live in
  [ -n "$parent" ] || { echo "Give the project id as the 3rd argument." >&2; exit 1; }
  [ -f "$1/$parent.md" ] || { echo "No project '$parent' in $1/ (ids: $(cd "$1" && for f in *.md; do printf '%s ' "${f%.md}"; done))" >&2; exit 1; }
}

write_new() {    # refuse to overwrite an existing file
  if [ -e "$1" ]; then echo "$1 already exists; not touching it." >&2; exit 1; fi
  cat > "$1"
  echo "Created $1"
}

case "$kind" in
  ds-project)
    mkdir -p "assets/img/projects/$slug"
    write_new "_projects/$slug.md" <<EOF
---
title: $yaml_title
project_id: $slug
order: 99
summary: 'One sentence a hiring manager can skim.'
stack: []
repo:
demo:
metric: ''
cover:        # e.g. /assets/img/projects/$slug/cover.png once the file exists
---

The problem, why it mattered, and the headline result.
EOF
    ;;
  ds-post)
    need_parent _projects
    mkdir -p "assets/img/posts/$slug"
    write_new "_posts/$today-$slug.md" <<EOF
---
title: $yaml_title
date: $today 09:00:00 $offset
categories: [Data Science]
tags: []
project: $parent
description: ''
image:        # e.g. /assets/img/posts/$slug/cover.png once the file exists
---

Write your post here.
EOF
    echo "To cite: put its references in _bibliography/$slug.bib, then use"
    echo "  {% cite key --file $slug %}  and  {% bibliography --file $slug --cited %}"
    ;;
  misc-project)
    mkdir -p "assets/img/misc/$slug"
    write_new "_misc/$slug.md" <<EOF
---
title: $yaml_title
kind: project
project_id: $slug
layout: misc-project
order: 99
summary: 'One line on what this project is.'
---

What this project is and where its code lives.
EOF
    ;;
  misc-doc)
    need_parent _misc
    mkdir -p "_misc/$parent" "assets/img/misc/$parent"
    write_new "_misc/$parent/$slug.md" <<EOF
---
title: $yaml_title
kind: doc
project: $parent
order: 99
updated: $today
---

Write the doc here.
EOF
    ;;
  *) usage ;;
esac
