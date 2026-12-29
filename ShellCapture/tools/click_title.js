// Clicks the document title in Preview's front window toolbar (opens the title
// menu), found by accessibility. Prints what it clicked or "not found".
function run() {
  const se = Application('System Events');
  const p = se.processes.byName('Preview');
  const w = p.windows[0];
  const all = w.entireContents();
  for (let i = 0; i < all.length; i++) {
    const el = all[i];
    let label = '';
    try { label = String(el.name() || '') + ' ' + String(el.value() || ''); } catch (e) {}
    let role = '';
    try { role = el.role(); } catch (e) {}
    if (label.indexOf('Report-2026') >= 0 && role !== 'AXWindow') {
      try { el.click(); return 'clicked ' + role; } catch (e) {
        try { el.actions.byName('AXPress').perform(); return 'pressed ' + role; } catch (e2) {}
      }
    }
  }
  return 'not found';
}
