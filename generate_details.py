import json, os

categories = {
  "animation": ["appear","disappear","tap","swipe","drag","focus","blur","scroll","morph","spectrum","glow","pulse","wave","bounce","spring"],
  "haptic": ["tap","longPress","swipe","drag","snap","celebrate","warn","error","impact","selection","alignment","level","rotate","zoom","edge"],
  "sound": ["click","tap","swipe","snap","celebrate","warn","error","tick","whoosh","chime","sub","pluck","sweep","shimmer","fade"],
  "visual": ["glow","blur","blurPlus","saturate","brighten","contrast","hue","shadow","reflection","rim","edge","pulse","wave","ripple","spark"],
  "gesture": ["tap","doubleTap","longPress","swipeL","swipeR","swipeUp","swipeD","drag","pinch","rotate","twoFinger","threeFinger","edgeSwipe","pull","release"],
  "transition": ["push","pop","fade","scale","slide","flip","rotate","blur","morph","cross","overlay","sheet","popover","expand","collapse"],
  "feedback": ["haptic","visual","audio","hybrid","subtle","normal","strong","error","success","warning","progress","complete","pending","cancel","retry"],
  "color": ["primary","secondary","tertiary","quaternary","accent","semantic","rgb","gradient","overlay","tint","emphasis","muted","ghost","state","disabled"],
  "typography": ["largeTitle","title","title2","headline","body","callout","subheadline","footnote","caption","caption2","mono","monoBold","monoLight","arabic","latin"],
  "accessibility": ["voiceOver","dynamicType","reducedMotion","reducedTransparency","highContrast","boldText","invertColors","withoutColor","largeContent","focus","rotor","customAction","announcement","hint","value"],
  "performance": ["throttled","cached","lazy","deferred","precomputed","pooled","background","highPriority","lowPriority","prefetch","dispose","coalesce","batch","debounced","coalesced"],
  "layout": ["center","leading","trailing","top","bottom","safeArea","intrinsic","adaptive","fixed","flexible","grid","stack","spacer","overlay","zStack"]
}

intensities = ["subtle","normal","expressive","dramatic"]
triggers = ["appear","tap","stateChange","scroll"]

details = []
counter = 1
for cat, bases in categories.items():
    for base in bases:
        for intensity in intensities:
            for trigger in triggers:
                details.append({
                    "id": f"{cat[:3].upper()}-{counter:04d}",
                    "category": cat,
                    "base": base,
                    "intensity": intensity,
                    "trigger": trigger,
                    "spec": f"{cat}/{base} @ {intensity} on {trigger}"
                })
                counter += 1

out = {"total": len(details), "categories": list(categories.keys()), "details": details}
path = os.path.join(os.path.dirname(__file__), "DETAILS_CATALOG.json")
with open(path, "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=2)
print(f"Generated {len(details)} details -> {path}")
