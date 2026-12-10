---
icon: fas fa-diagram-project
order: 1
title: Projects
---

{% assign projects = site.projects | sort: "order" %}
{% for project in projects %}

<h2><a href="{{ project.url | relative_url }}">{{ project.title | escape }}</a></h2>

{{ project.summary }}

{% if project.stack.size > 0 %}{% for tech in project.stack %}`{{ tech }}` {% endfor %}{% endif %}

{% endfor %}
