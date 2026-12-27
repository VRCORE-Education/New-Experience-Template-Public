class_name AvatarParts
extends RefCounted
## The student avatars' parts: simple stand-in children made of interchangeable meshes by
## tools/make_stand_in_avatars.gd and kept in assets/avatar/. To use characters of your own, see
## docs/adding-your-art.md. Avatar space: eyes at the origin, -Z
## ahead, metres of the child.

## The child: eyes and hips above the floor (m).
const EYE_REST := 1.2566
const HIP_REST := 0.7100

## Tops, [build (0 boy, 1 girl)][top]: [mesh, triangles], and what the Avatar UI calls each (CoreLook hat).
const TOPS := [[["res://assets/avatar/sk_top_0_0.res", 672], ["res://assets/avatar/sk_top_0_1.res", 440], ["res://assets/avatar/sk_top_0_2.res", 688], ["res://assets/avatar/sk_top_0_3.res", 840], ["res://assets/avatar/sk_top_0_4.res", 812], ["res://assets/avatar/sk_top_0_5.res", 448], ["res://assets/avatar/sk_top_0_6.res", 588], ["res://assets/avatar/sk_top_0_7.res", 616], ["res://assets/avatar/sk_top_0_8.res", 812], ["res://assets/avatar/sk_top_0_9.res", 448], ["res://assets/avatar/sk_top_0_10.res", 364]], [["res://assets/avatar/sk_top_1_0.res", 672], ["res://assets/avatar/sk_top_1_1.res", 440], ["res://assets/avatar/sk_top_1_2.res", 688], ["res://assets/avatar/sk_top_1_3.res", 840], ["res://assets/avatar/sk_top_1_4.res", 812], ["res://assets/avatar/sk_top_1_5.res", 448], ["res://assets/avatar/sk_top_1_6.res", 588], ["res://assets/avatar/sk_top_1_7.res", 616], ["res://assets/avatar/sk_top_1_8.res", 812], ["res://assets/avatar/sk_top_1_9.res", 448], ["res://assets/avatar/sk_top_1_10.res", 364]]]
const TOP_NAMES := ["Tank top", "V-neck", "Shirt", "Puffer vest", "Hooded vest", "Open shirt", "Scarf top", "Polo", "Hoodie", "Vest top", "T-shirt"]

## Bottoms (hips, lower legs, shoes), [build][bottoms]: [mesh, triangles], and their names (CoreLook cloth).
const BOTTOMS := [[["res://assets/avatar/sk_bottom_0_0.res", 1072], ["res://assets/avatar/sk_bottom_0_1.res", 1072], ["res://assets/avatar/sk_bottom_0_2.res", 968], ["res://assets/avatar/sk_bottom_0_3.res", 896], ["res://assets/avatar/sk_bottom_0_4.res", 1128], ["res://assets/avatar/sk_bottom_0_5.res", 896], ["res://assets/avatar/sk_bottom_0_6.res", 896], ["res://assets/avatar/sk_bottom_0_7.res", 868], ["res://assets/avatar/sk_bottom_0_8.res", 812], ["res://assets/avatar/sk_bottom_0_9.res", 1092], ["res://assets/avatar/sk_bottom_0_10.res", 988], ["res://assets/avatar/sk_bottom_0_11.res", 1228]], [["res://assets/avatar/sk_bottom_1_0.res", 1072], ["res://assets/avatar/sk_bottom_1_1.res", 1072], ["res://assets/avatar/sk_bottom_1_2.res", 968], ["res://assets/avatar/sk_bottom_1_3.res", 896], ["res://assets/avatar/sk_bottom_1_4.res", 1128], ["res://assets/avatar/sk_bottom_1_5.res", 896], ["res://assets/avatar/sk_bottom_1_6.res", 896], ["res://assets/avatar/sk_bottom_1_7.res", 868], ["res://assets/avatar/sk_bottom_1_8.res", 812], ["res://assets/avatar/sk_bottom_1_9.res", 1092], ["res://assets/avatar/sk_bottom_1_10.res", 988], ["res://assets/avatar/sk_bottom_1_11.res", 1228]]]
const BOTTOM_NAMES := ["Jeans", "Khakis", "Star trousers", "Shorts", "Boot shorts", "Cargo capris", "Capris", "Long skirt", "Skirt", "Frill skirt", "Belted skirt", "Laced skirt"]

## Heads (faces), [build][face]: [mesh, triangles].
const HEADS := [[["res://assets/avatar/sk_head_0_0.res", 1196], ["res://assets/avatar/sk_head_0_1.res", 1196], ["res://assets/avatar/sk_head_0_2.res", 1196], ["res://assets/avatar/sk_head_0_3.res", 1196], ["res://assets/avatar/sk_head_0_4.res", 1196], ["res://assets/avatar/sk_head_0_5.res", 1196], ["res://assets/avatar/sk_head_0_6.res", 1196], ["res://assets/avatar/sk_head_0_7.res", 1196]], [["res://assets/avatar/sk_head_1_0.res", 1196], ["res://assets/avatar/sk_head_1_1.res", 1196], ["res://assets/avatar/sk_head_1_2.res", 1196], ["res://assets/avatar/sk_head_1_3.res", 1196], ["res://assets/avatar/sk_head_1_4.res", 1196], ["res://assets/avatar/sk_head_1_5.res", 1196], ["res://assets/avatar/sk_head_1_6.res", 1196], ["res://assets/avatar/sk_head_1_7.res", 1196]]]

## Hairstyles, [build][hair]: [name, mesh, triangles].
const HAIRS := [[["b02", "res://assets/avatar/sk_hair_0_b02.res", 584], ["b06", "res://assets/avatar/sk_hair_0_b06.res", 1034], ["b03", "res://assets/avatar/sk_hair_0_b03.res", 800], ["b08", "res://assets/avatar/sk_hair_0_b08.res", 224], ["c03", "res://assets/avatar/sk_hair_0_c03.res", 448], ["b01", "res://assets/avatar/sk_hair_0_b01.res", 448], ["c06", "res://assets/avatar/sk_hair_0_c06.res", 674]], [["b09", "res://assets/avatar/sk_hair_1_b09.res", 538], ["c04", "res://assets/avatar/sk_hair_1_c04.res", 404], ["c02", "res://assets/avatar/sk_hair_1_c02.res", 336], ["b05", "res://assets/avatar/sk_hair_1_b05.res", 448], ["c01", "res://assets/avatar/sk_hair_1_c01.res", 336], ["c05", "res://assets/avatar/sk_hair_1_c05.res", 314], ["b07", "res://assets/avatar/sk_hair_1_b07.res", 1016], ["b04", "res://assets/avatar/sk_hair_1_b04.res", 364], ["b10", "res://assets/avatar/sk_hair_1_b10.res", 1304]]]

## The far avatar, [build]: the first top and bottoms, first face and hair, in one mesh (also a ghost's shape).
const LODS := ["res://assets/avatar/sk_lod_0.res", "res://assets/avatar/sk_lod_1.res"]
## And without the bottoms (from the waist up), [build].
const LODS_TOP := ["res://assets/avatar/sk_lod_top_0.res", "res://assets/avatar/sk_lod_top_1.res"]

## Each build's bare hand, right then left, [build]: mesh. A classmate's hands are fists where their
## controllers are.
const HANDS := ["res://assets/avatar/sk_hand_0.res", "res://assets/avatar/sk_hand_1.res"]
const HANDS_L := ["res://assets/avatar/sk_hand_0_l.res", "res://assets/avatar/sk_hand_1_l.res"]

## The far avatar's hands, right and left.
const HAND_FAR := "res://assets/avatar/hand_far.res"
const HAND_FAR_L := "res://assets/avatar/hand_far_l.res"
