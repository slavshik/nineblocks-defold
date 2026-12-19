components {
  id: "game"
  component: "/main/game.script"
}
embedded_components {
  id: "sprite_factory"
  type: "factory"
  data: "prototype: \"/main/proto/sprite.go\"\n"
}
embedded_components {
  id: "panel_factory"
  type: "factory"
  data: "prototype: \"/main/proto/panel.go\"\n"
}
embedded_components {
  id: "text_c_factory"
  type: "factory"
  data: "prototype: \"/main/proto/text_c.go\"\n"
}
embedded_components {
  id: "text_l_factory"
  type: "factory"
  data: "prototype: \"/main/proto/text_l.go\"\n"
}
