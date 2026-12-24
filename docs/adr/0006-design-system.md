# ADR 0006: Design system with ViewComponent, DaisyUI 5, Lookbook and Blueprint

## Context

Views duplicated DaisyUI markup and hardcoded copy. We want a documented component
library with strict variant maps and accessible defaults, maintained with the official
daisyUI guidance and rendered previews for every component.

## Decision

- Build reusable UI with `ViewComponent` components under `app/components/ui/`, using
  DaisyUI 5 classes and Tailwind 4. Each component exposes strict `VARIANTS`/size maps
  (unknown values raise) and normalizes HTML options through `Ui::HtmlOptions`.
- Document every component with a `ViewComponent::Preview` in
  `spec/components/previews/ui/` and cover it with a component spec in
  `spec/components/ui/`. Lookbook is the preview browser in development.
- Use the official daisyUI Blueprint MCP workflow (setup expert, rules enforcer,
  component syntax expert, quality inspector) before writing or changing daisyUI
  markup. Icons use Lucide through `app/javascript/icons.js` and `data-lucide`
  placeholders; copied SVG paths are not allowed.
- Core component set includes buttons/links, badges, alerts, cards, page header, form
  card, text/select/checkbox fields, icon, modal, empty state and pagination.
- Enforce `btn-sm` sizing across views/components with `spec/lint/button_size_spec.rb`.
  Forms use `form_with`/FormBuilder and `Ui::` field components where available.
- UI copy and validation messages live in `config/locales/pt-BR.yml` and
  `config/locales/models/*_pt-BR.yml`; identifiers and code stay in `en-US`.

## Consequences

- New screens compose existing components instead of hand-writing DaisyUI classes.
- Component changes require preview + spec coverage and a Blueprint quality review;
  Lookbook stays development-only and is absent from production images.
