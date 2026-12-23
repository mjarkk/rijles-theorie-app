import 'package:flutter/material.dart';

import '../models/scene.dart';

const grass = Color(0xFFB4DB9B);
const grassDark = Color(0xFF96C67C);
const asphalt = Color(0xFF7F868F);
const kerb = Color(0xFFD3D6DA);
const pavement = Color(0xFFE2DED6);
const sand = Color(0xFFE6C98F);
const sandDark = Color(0xFFCFAE70);
const cycleRed = Color(0xFFC9604E);
const brick = Color(0xFFD3AE98);
const brickDark = Color(0xFFB98F78);
const drivewayGrey = Color(0xFFC0B8AC);
const drivewayJoint = Color(0xFFA39A8D);
const rampLight = Color(0xFFF1EFEA);
const rampDark = Color(0xFFA9A59C);
const steel = Color(0xFF6D757E);
const ink = Color(0xFF23303F);
const learner = Color(0xFFFF7A00);

const haloSelected = Color(0xFF0B6FD6);
const haloCorrect = Color(0xFF17803F);
const haloWrong = Color(0xFFC8202B);

const _others = [
  Color(0xFF7B4FD0),
  Color(0xFF00857A),
  Color(0xFFC2247B),
  Color(0xFF2F55B5),
  Color(0xFF8A5A2B),
  Color(0xFF4B5563),
];

/// One colour per actor, shared by its body, arrow and label.
Map<String, Color> actorColors(Scene s) {
  final colors = <String, Color>{};
  var next = 0;
  for (final a in s.actors) {
    colors[a.id] = switch (a) {
      SceneActor(id: 'jij') => learner,
      SceneActor(kind: ActorKind.ambulance) => const Color(0xFFF5C400),
      SceneActor(kind: ActorKind.politie) => const Color(0xFF1747A6),
      _ => _others[next++ % _others.length],
    };
  }
  return colors;
}
