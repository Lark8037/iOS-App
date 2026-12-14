# Display-only avatar ownership

- When a display-only child is explicitly requested to have its own view model, derive an immutable presentation synchronously from the parent's existing observable account snapshot. Avoid a second session observer, retained child `@State`, or callback bus: these can diverge during live plan updates or logout freeze.
- Keep tier/artwork selection in the child model and map semantic artwork outputs to asset names and named Color constants in SwiftUI. Preserve metered Build-a-Plan's Custom label when reusing non-Pro artwork.
- Preserve supplied PDF bytes and native page dimensions. Enable `preserves-vector-representation` and original rendering in the asset catalog, but do not call the original artwork wholly vector without inspecting it: PDFs can contain embedded raster images.
- For a flush artwork/label join, round only the artwork's top corners and label's bottom corners. Start the label's open border at the join with butt caps; inset only its sides/bottom by half the stroke width. Subtract half the stroke width from the centerline corner radius to retain the intended outer radius.
- Verify new Swift source references, group paths and source-phase membership separately from the existing catalog resource phase. Hash/manifest/PDF-render checks and syntax parsers are not native asset-catalog or SwiftUI build evidence.
