# ADR 0006: Design system with ViewComponent, DaisyUI 5, Lookbook and Blueprint

## Context

Views duplicated DaisyUI markup and hardcoded copy. We want a documented component
library with strict variant maps and accessible defaults, maintained with the official
daisyUI guidance and rendered previews for every component. The product now carries
the **Ateliê Editorial** identity: warm, tactile and editorial, closer to a fashion
atelier than a generic AI/SaaS dashboard.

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

### Ateliê Editorial theme tokens

`app/assets/stylesheets/application.tailwind.css` registers a single default custom
DaisyUI 5 theme, `omnimoda` (no theme switcher or runtime `data-theme` toggling):

- Surfaces: `base-100 #f7f4ef` (warm paper), `base-200 #efeae2` (soft surface and
  table headers), `base-300 #dfd9ce` (hairline borders), `base-content #1a1817`
  (charcoal ink).
- Brand colors: `primary #233329` (atelier forest green) with `#f7f4ef` content,
  `secondary #b45a3c` (terracotta) with `#fffaf7` content, `accent #5c554e`
  (muted ink/labels), `neutral #1a1817`; semantic `info #2d5a7b`, `success #2e6a4a`,
  `warning #9a6324`, `error #a6342d`.
- Shape and depth: `--radius-selector: 0.25rem`, `--radius-field: 0.375rem`,
  `--radius-box: 0.5rem`, `--border: 1px`, `--depth: 0`, `--noise: 0`. Surfaces are
  flat: no drop shadows or decorative gradients; use `border border-base-300`,
  `bg-white` where contrast aids reading, and muted text via `text-accent`.
- Typography tokens: `--font-display: "Fraunces", Georgia, serif`,
  `--font-sans: "DM Sans", system-ui, sans-serif`,
  `--font-mono: "IBM Plex Mono", ui-monospace, monospace`. The application and
  Lookbook preview layouts load Google Fonts (Fraunces, DM Sans, IBM Plex Mono) with
  preconnect links; no restrictive CSP is configured for fonts.
- Application: `font-sans` is the default body font on the paper background;
  page titles (`h1` / `Ui::PageHeaderComponent`) use `font-display` with
  `tracking-tight`; field and table labels use small uppercase `tracking-wide`
  `text-accent` labels; SKUs, prices (`R$`), stock counts, reservation countdowns and
  order codes use `font-mono tabular-nums`.

### Ateliê Editorial components and icons

- Cards, form cards, empty states, modals and table wrappers are crisp hairline
  surfaces (`bg-white border border-base-300 shadow-none`, `rounded-md`/`rounded-box`).
  `PageHeaderComponent` renders the display title, muted subtitle and a bottom
  `border-b border-base-300` with right-aligned actions.
- `BadgeComponent` uses `rounded-sm` and subtle semantic soft tints; buttons and link
  buttons render flat `btn-sm` controls (`primary`, `outline` on white with
  `border-base-300`, `ghost`) without pill shapes or shadows.
- `TextFieldComponent`, `SelectFieldComponent` and `CheckboxFieldComponent` use
  `rounded-md` inputs, uppercase tracking-wide `text-accent` labels and localized
  error/hint text.
- Prefer retail/atelier Lucide icons: `message-circle`, `tag`, `package`, `shirt`,
  `receipt-text`, `circle-check`/`check-circle`, `user-round`, `sliders-horizontal`,
  `store`. Avoid AI-cliché icons such as `sparkles`, `bot`, `wand-2` and `brain`.

### Verbal identity and storefront neutrality

- Copy is pt-BR via I18n only, in plain Brazilian fashion-retail language. Use direct
  infinitive actions (for example "Salvar peça", "Separar e gerar Pix", "Confirmar
  pagamento", "Assumir conversa") and avoid AI/SaaS jargon or hype words ("Agente de
  IA", "Agent Runs", "Gerado por IA", "Handoff humano", "Provador Virtual com IA",
  "Reserva TTL", "Checkout Pix", "potencialize", "revolucione", "ecossistema
  omnichannel", "impulsionado por IA", "seamless"). Use natural terms such as
  "Atendimento automático", "Histórico de respostas", "Resposta automática", "Passar
  para a equipe", "Provar no corpo", "Peças separadas" and "Reservar e pagar no Pix".
- The **Admin** carries the full Ateliê Editorial identity. The public storefront
  `/s/:store_slug` stays neutral so each customer store's brand and product
  photography remain the hero: white hairline surfaces, no decorative gradients or
  drop shadows, no imposed display typography on tenant names; only data typography
  (prices, SKUs, order codes and countdowns in `font-mono tabular-nums`) is shared.

## Consequences

- New screens compose existing components instead of hand-writing DaisyUI classes.
- Component changes require preview + spec coverage and a Blueprint quality review;
  Lookbook stays development-only and is absent from production images.
- Theme tokens, typography, icon preferences and pt-BR verbal rules are part of the
  design contract; future screens should reuse them instead of introducing new
  palettes, shadows, gradients or generic SaaS copy.
