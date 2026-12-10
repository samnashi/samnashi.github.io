---
icon: fas fa-toolbox
order: 6
title: Misc
---

Side projects and technical notes outside data science.

{% assign misc_projects = site.misc | where: "kind", "project" | sort: "order" %}
{% for p in misc_projects %}

<h2><a href="{{ p.url | relative_url }}">{{ p.title | escape }}</a></h2>

{{ p.summary }}

{% endfor %}
