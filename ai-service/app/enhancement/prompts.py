# Original fixed prompts by NhanTr, ported from the Nest image service.
from types import MappingProxyType

PROMPTS = MappingProxyType(
    {
        "handwritten_diary": """Edit the supplied image while preserving the main subject, composition,
faces, identity, body shape, and natural colors. Add a stylish, relaxed,
casual hand-drawn overlay using thin white pen lines. Lines should feel
slightly rough, gently imperfect, and mostly continuous. Add a few contour
lines that follow the outside edges of prominent objects. Use very few arrows
or dotted paths to guide the eye.

Add no more than two extremely short handwritten Vietnamese comments, each
one to four words, in a positive, sweet, diary-like emotional voice. Keep all
writing away from faces and important subject details. Add only a restrained
number of small steam marks, sparkles, hearts, or simple emoticon faces. Leave
generous negative space. Do not overcrowd the image, replace the background,
alter the primary subject, add a logo, or add a watermark.""",
        "subject_sticker": """Identify the single primary subject in the supplied image. Remove the entire
background precisely while preserving the subject's recognizable appearance,
edges, proportions, details, and natural colors. Center and scale the isolated
subject slightly inward (occupying roughly 70% to 85% of the canvas) on a
perfectly flat, solid, uniform chroma-key green background (#00FF00, RGB 0, 255, 0)
so a clear green margin surrounds the entire sticker on all four sides.
Add one clean, continuous, closed, evenly thick white die-cut sticker outline
around the entire subject, separating any green details on the subject from the
green background. The green background will be removed by software. Do not
simulate transparency with a checkerboard. Do not add text, shadow, gradients,
vignette, texture, decoration, a logo, or a watermark.""",
        "film_vintage": """Edit the supplied image to look like a print from warm 35 mm color film.
Preserve the main subject, framing, faces, identity, expressions, and body
proportions. Keep the original scene and natural skin tones recognizable.

Give sunlit areas a soft amber glow, lift the deepest blacks slightly, and
let bright highlights fade gently into cream. Add fine, irregular film grain
that leaves facial details clear. Do not add scratches, a date stamp, borders,
text, a logo, or a watermark.""",
        "anime_illustration": """Redraw the supplied image as a hand-drawn anime illustration. Preserve the
main subject, composition, pose, and proportions. Keep faces recognizable by
retaining each person's identity, age, expression, eye shape, and hairstyle.

Use clean, tapered ink lines and two or three distinct tones of cel shading
that follow the original light. Paint the existing background in softer detail
to bring the subject forward. Do not enlarge eyes, invent characters, change
clothing, or add text, a logo, or a watermark.""",
        "watercolor_painting": """Paint the supplied image in transparent watercolor on lightly textured paper.
Preserve the main subject, framing, proportions, faces, identity, and expressions.
Keep the original setting and the direction of the light.

Build color in thin overlapping washes. Let pigments blend at the edges of
background shapes and leave small areas of bare paper for highlights. Use
precise brushstrokes around eyes and other defining details. Do not add a
frame, signature, text, a logo, or a watermark.""",
        "cinematic_night": """Relight the supplied image as a cinematic night photograph. Preserve the
main subject, framing, pose, faces, identity, expressions, and natural skin
tones. Retain the original surroundings and perspective.

Use deep blue ambient light and soft, warm highlights from plausible light
sources in the scene. Keep detail in the shadows and enough light on faces
to read expressions clearly. Limit bloom to the brightest points. Do not
add neon signs, new scenery, text, a logo, or a watermark.""",
    }
)
