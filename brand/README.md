<img src="logo-wordmark.svg" alt="DW Security Services, LLC" width="330">

# Brand guide

DW Security Services, LLC is a **fictional** eDiscovery provider. Its
platform, controls and evidence are real
([what is real and what is simulated](../compliance/documents/statement-real-and-simulated.md)).
This folder is the single source of its brand. Every page and diagram reads
the files here; nothing copies a color or a logo by hand.

| File | What it is | Read by |
|---|---|---|
| `logo-mark.svg` | The DW mark on its own | The compliance site's favicon |
| `logo-wordmark.svg` | The mark with the company name | The compliance site's header; this page |
| `colors.json` | Every brand color, light and dark | The compliance site's stylesheet, which the diagrams inherit |

Approved by the owner on 2026-10-15. Changed only through pull requests.

## The logo

- **Construction:** a D and a W drawn as strokes 8 units wide, with round
  joins, on a 104 × 76 grid. The **D sits 20 units higher than the W**, so
  the pair reads as a step: the company's name and its two-letter mark at
  once.
- **Drawn, not typed:** the letters are vector paths, so the mark looks the
  same on every computer and depends on no font license. The company name
  in the wordmark is set in the system's sans-serif font.
- **Colors follow the page:** each file sets its colors through CSS
  variables (`--logo-d`, `--logo-w`, `--logo-name`, `--logo-sub`,
  `--logo-rule`) with the light-theme colors as defaults. Opened on its
  own, a file uses the defaults; embedded in a page, it follows that page's
  light or dark theme.

**Rules:**

- Smallest sizes: the mark 16 pixels high, the wordmark 40 pixels high.
- Clear space on every side: at least half the height of the D.
- Never stretch, rotate, outline or recolor the logo outside this palette,
  and never level the two letters.
- On public pages, the brand always appears with the statement that the
  company is fictional. The compliance site carries it in every page's
  footer.

## Colors

`brandBlue` and `brandGray` are **decorative**: the logo, borders, rules and
diagram lines. **They are never used for text**, because on white they fall
below the WCAG 2.2 contrast minimum of 4.5:1 for normal text. Links use the
deeper `link` blue.

| Token | Light | Dark | Used for |
|---|---|---|---|
| `page` | `#F5F7F9` | `#16191D` | Page background (light gray) |
| `card` | `#FFFFFF` | `#1E2227` | Cards, tables, the header |
| `text` | `#2B2F33` | `#E6E9EC` | Body text |
| `muted` | `#5F6670` | `#A3AAB2` | Secondary text, metadata |
| `line` | `#DCE1E6` | `#2E343B` | Hairlines and table borders |
| `link` | `#2F6FAE` | `#8DBDEB` | Links |
| `brandBlue` | `#5B9BD5` | `#7FB4E6` | The D; the header rule; accents; diagram lines |
| `brandTint` | `#EAF3FB` | `#1C2A38` | Table headers, status notes, highlighted diagram boxes |
| `brandGray` | `#9A9EA3` | `#B4B9BF` | The W |
| `ok`, `partial`, `no` | `#1E7A46`, `#9A6A00`, `#B3261E` | `#6FCF97`, `#E2B04A`, `#F28B82` | Compliance status |

### Contrast (WCAG 2.2)

Ratios are computed from the values above; 4.5:1 is the minimum for normal
text (criterion 1.4.3), 3:1 for graphics (1.4.11).

| Pair | Light | Dark |
|---|---|---|
| `text` on `page` | 12.6 | 14.5 |
| `muted` on `page` / `card` | 5.4 / 5.8 | 7.5 / 6.8 |
| `link` on `card` / `page` / `brandTint` | 5.2 / 4.9 / 4.7 | 8.1 / 8.9 / 7.4 |
| `ok` / `partial` / `no` on `card` | 5.3 / 4.7 / 6.5 | 8.4 / 8.0 / 6.7 |
| `brandBlue` on `card` (graphics only) | 3.0 | 7.3 |
| `brandGray` on `card` (logo only) | 2.7 | 8.1 |

Every text pair passes AA in both themes. `brandBlue` meets the 3:1
minimum for graphics. `brandGray` is used only in the logo, which WCAG
exempts from contrast requirements.

## Typography

"Segoe UI", then the system's sans-serif (`system-ui`, `-apple-system`,
Helvetica, Arial). Regular for body text, semibold (600) for headings.
