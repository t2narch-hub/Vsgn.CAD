vsgn_units : dialog {
  label = "Drawing Units";
  : text { key = "current"; width = 46; }
  : popup_list { key = "from"; label = "Drawn in:"; edit_width = 18; }
  : popup_list { key = "to"; label = "New unit:"; edit_width = 18; }
  : toggle { key = "scale"; label = "Scale model space objects to the new unit"; }
  : text { key = "hint"; width = 46; }
  ok_cancel;
}

vsgn_solids : dialog {
  label = "Remove Solids";
  : text { key = "total"; width = 46; }
  : boxed_column {
    label = "Delete from";
    : toggle { key = "model"; label = "Model space"; }
    : toggle { key = "layout"; label = "Layouts"; }
    : toggle { key = "block"; label = "Block definitions (changes every insert)"; }
  }
  : toggle { key = "locked"; label = "Include locked layers"; }
  : text { key = "count"; width = 46; }
  ok_cancel;
}

vsgn_dim : dialog {
  label = "Quick Dim Style";
  : text { key = "target"; width = 50; }
  : edit_box { key = "text"; label = "Text size:"; edit_width = 22; allow_accept = true; }
  : popup_list { key = "mark"; label = "Tick mark:"; edit_width = 22; }
  : popup_list { key = "precision"; label = "Unit precision:"; edit_width = 22; }
  : text { value = "Arial, aligned with the dimension line. Tick, offset and extensions = text size / 2."; }
  : edit_box { key = "name"; label = "Save as style:"; edit_width = 32; edit_limit = 200; }
  : text { key = "layer"; width = 50; }
  : text { key = "hint"; width = 60; }
  ok_cancel;
}

vsgn_pdf : dialog {
  label = "PDF to CAD";
  : text { key = "found"; width = 56; }
  : edit_box { key = "scale"; label = "Drawing scale 1 :"; edit_width = 10; allow_accept = true; }
  : text { key = "size"; width = 56; }
  : text { value = "If this is smaller than the sheet the scale was made for, correct the scale."; }
  : text { key = "file"; width = 56; }
  : text { key = "hint"; width = 56; }
  ok_cancel;
}
