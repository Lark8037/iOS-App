# tvOS flag resolution audits

## Trace the actual target before choosing replacement artwork

- Read live issue context and pin the source head. Trace tvOS `UIImage(named:)` call sites and PBX resource membership. TV country cards use lowercase `<country>-s`; home/detail backgrounds use `<country>-l`. Do not substitute similarly named uppercase iOS or HomeWidget catalogs without proving their target membership.
- Inventory both `WindscribeTV/Supporting Files/SmallFlags.xcassets` and `LargeFlags.xcassets`, including each `Contents.json`. Compare binary contents, not the small/large filename labels.
- Inspect PDF page size with `pdfinfo` and embedded bitmaps with `pdfimages -list`. PDF extension alone does not prove vector artwork; point dimensions are not pixel resolution. Render existing PDFs directly at the intended output width to check source detail, labeling this explicitly as a source render rather than tvOS runtime proof.
- Inspect `properties.preserves-vector-representation` alongside PDF dimensions. Without preserved vector data, a small PDF can become a small build-time raster that UIKit enlarges. Confirm exact compiled renditions/runtime appearance on Apple tooling before calling a catalog-setting change validated. Existing scalable source may eliminate the need to obtain new artwork.
- Compare known-good TV assets at the same surface, not iOS list icons. Keep full-screen background size separate from tile size and screen pixel scale.
- When exporting TV PNG backgrounds, render directly from vector PDFs at final resolution instead of enlarging an existing bitmap. Supply uncropped original-aspect exports separately from 16:9 screen-sized crops. Inspect edge-positioned emblems: a centered aspect-fill crop can clip Uruguay's sun. If shifting the crop to preserve artwork, label that departure from the app's centered framing. Verify PNG dimensions, every country, archive integrity, and final rendered previews before delivery; use a ZIP to preserve original bytes.
- Compare alternate iOS PNGs/SVGs and widget assets only as potential existing sources; a high pixel count can still be an upscale, and tiny simplified vector icons are not equivalent detailed flag artwork.
- Use path-specific commit history (`glab api "projects/:id/repository/commits?path=<path>"`) when the local clone is shallow. Shallow boundaries can misleadingly attribute an asset to unrelated merge commits.

Earlier audits found TV flag PDFs with identical small/large bytes, no embedded bitmaps, and no preserve-vector property, and TV background PNGs at 2× tile size; re-read live assets rather than trusting this.

Apple schema: https://developer.apple.com/library/archive/documentation/Xcode/Reference/xcode_ref-Asset_Catalog_Format/ImageSetType.html
