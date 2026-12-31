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
  : text { key = "real"; width = 60; }
  : text { key = "found"; width = 60; }
  : row {
    : edit_box { key = "scale"; label = "Drawing scale 1 :"; edit_width = 14; allow_accept = true; }
    : button { key = "pick"; label = "Pick 2 points <"; fixed_width = true; }
  }
  : text { key = "size"; width = 56; }
  : text { key = "file"; width = 56; }
  : text { key = "hint"; width = 66; }
  ok_cancel;
}

vsgn_pdf_file : dialog {
  label = "PDF to CAD";
  : row {
    : edit_box { key = "path"; label = "Folder or PDF:"; edit_width = 96; edit_limit = 255; allow_accept = true; }
    : button { key = "browse"; label = "Browse..."; fixed_width = true; }
  }
  : list_box { key = "files"; width = 122; height = 26; fixed_width_font = false; tabs = "98"; }
  : row {
    : edit_box { key = "filter"; label = "Name contains:"; edit_width = 30; }
    : edit_box { key = "page"; label = "Page:"; edit_width = 6; fixed_width = true; }
    : text { key = "hint"; width = 44; }
  }
  ok_cancel;
}
