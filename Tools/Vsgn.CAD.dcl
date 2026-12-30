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
