// Dumps the menu bar of a running app (System Events accessibility) as JSON:
// every menu, its items in order (separators as ""), enabled state, shortcut
// character / glyph / modifiers, and one level of submenu item names.
// Usage: osascript -l JavaScript menu_dump.js <process name>
function run(argv) {
  const se = Application('System Events');
  const proc = se.processes.byName(argv[0] || 'Preview');
  const bar = proc.menuBars[0];
  const attr = (el, n) => { try { return el.attributes.byName(n).value(); } catch (e) { return null; } };
  const out = [];
  const items = bar.menuBarItems();
  for (let i = 0; i < items.length; i++) {
    const mbi = items[i];
    const menu = { menu: mbi.name(), items: [] };
    try {
      const mis = mbi.menus[0].menuItems();
      for (let j = 0; j < mis.length; j++) {
        const mi = mis[j];
        const rec = { name: mi.name() || '' };
        try { rec.enabled = mi.enabled(); } catch (e) {}
        rec.key = attr(mi, 'AXMenuItemCmdChar');
        rec.glyph = attr(mi, 'AXMenuItemCmdGlyph');
        rec.vkey = attr(mi, 'AXMenuItemCmdVirtualKey');
        rec.mods = attr(mi, 'AXMenuItemCmdModifiers');
        rec.mark = attr(mi, 'AXMenuItemMarkChar');
        try {
          if (mi.menus.length > 0) {
            const subs = mi.menus[0].menuItems();
            rec.sub = subs.map(s => {
              const r = { name: s.name() || '' };
              r.key = attr(s, 'AXMenuItemCmdChar'); r.mods = attr(s, 'AXMenuItemCmdModifiers');
              r.glyph = attr(s, 'AXMenuItemCmdGlyph');
              try { r.enabled = s.enabled(); } catch (e) {}
              return r;
            });
          }
        } catch (e) {}
        menu.items.push(rec);
      }
    } catch (e) { menu.error = String(e); }
    out.push(menu);
  }
  return JSON.stringify(out, null, 1);
}
