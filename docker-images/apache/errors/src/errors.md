---
pagination:
  data: errors
  size: 1
  alias: error
permalink: "{{ error.code }}/index.html"
layout: "layouts/error.html"
eleventyComputed:
  title: "{{ error.code | safe }}"
  subtitle: "{{ error.subtitle | safe }}"
---

# {{ title | escape }}

## {{ subtitle | escape }}
