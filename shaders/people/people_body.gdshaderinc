// Where each vertex of a classmate's avatar goes and what colour it is, shared by people_body (drawn as usual),
// people_ghost (a classmate in another trade room) and people_xray (seen through walls), so all three draw exactly
// the same shape.
// The meshes are made by tools/make_stand_in_avatars.gd, each part variant one MultiMesh (scripts/foundation/classmates.gd).
// The template has no teams, so the team classes below (shape 0) always take their no-team branch, and classes 6 to 8
// (a thing held in the hand) never appear.
//   COLOR            the instance colour: the student's top colour (linear), for the x-ray and the ghost, and in
//                    alpha how strongly this copy is x-rayed (drawn as usual) or how much of the ghost shows
//   INSTANCE_CUSTOM  x the student's standing eye height (m), y their eye height now (m): the legs squash between
//                    the hips and the floor when they crouch; z 16 * their trim colour + the team's shape * 4 + the
//                    glow (shape 0 none, 1 triangle, 2 ring; glow 0 dark to 1 lit, more for a flash; the template
//                    has no teams and no glow, so there 2 in the glow's place means a hard hat is on); w their look's
//                    colours, packed (CoreLook: skin + 10 hair colour + 80 clothes). Kept apart because a headset
//                    stores these as half floats, exact for whole numbers only up to 2048 (AvatarLook.packed).
//   UV               x the vertex's own colour from the pack's atlas (sRGB, r + 256 g + 65536 b), y its tone (how
//                    much darker or lighter than its class's reference swatch)
//   UV2              x its class, y flags (1 triangle only, 2 ring only, 4 legs, 8 turned to face the viewer)
// Classes: 0 its own colour, 1 skin, 2 hair, 3 clothes, 4 trim (the team's in play), 5 the suit's lights (the
// team's glow in play), 6 team (neutral before teams: the blaster's body), 7 team dark, 8 the blaster's glow, 9 the
// marker over the head, 10 a hand (bare skin before teams, the team's glove after).
// Lit by a fixed light in the model's own frame, per vertex: an image hanging from the ceiling looks exactly like
// the student it's an image of, and nothing depends on where the viewer's head points.

uniform vec3 marker_c = vec3(0.0, 0.27, 0.07);   // PeopleMesh.MARKER_AT
uniform float eye_rest = 1.6636;                 // AvatarParts.EYE_REST
uniform float hip_rest = 0.8763;                 // AvatarParts.HIP_REST
// A hard hat (Classmates sets these): inside it, in the head's frame, an ellipsoid from the brim up.
// Hair above the brim is pulled inside it, so no spike, bun or curl pokes out through the hat.
// A world's own light (Classmates.set_light sets these): with world_lit on, the avatar is lit
// as the rooms are, by the sun's direction and colour in the world's frame and a sky-to-ground fill, per vertex,
// instead of the fixed toy light. World space and positions only, so nothing changes as the viewer's head turns.
// Off (the default, and the Avatar UI's preview), the toy light.
uniform bool world_lit = false;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);     // towards the sun, world frame
uniform vec3 sun_col = vec3(0.5);               // the sun's colour times its strength on the avatar
uniform vec3 sky_fill = vec3(0.6);              // fill from above...
uniform vec3 ground_fill = vec3(0.45);          // ...and from the ground below
uniform vec3 hat_c = vec3(0.0, 0.035, 0.055);
uniform vec3 hat_r = vec3(0.135, 0.2, 0.15);

varying vec3 v_col;
varying vec4 v_team;

const vec3 KEY_LIGHT = vec3(0.34, 0.8, -0.49);

// CoreLook's palettes (sRGB), so a colour reads the same everywhere
const vec3 SKIN[10] = vec3[10](vec3(0.945, 0.816, 0.706), vec3(0.937, 0.776, 0.647), vec3(0.890, 0.694, 0.545),
	vec3(0.824, 0.608, 0.447), vec3(0.741, 0.518, 0.361), vec3(0.635, 0.420, 0.275), vec3(0.541, 0.337, 0.212),
	vec3(0.439, 0.263, 0.161), vec3(0.337, 0.196, 0.118), vec3(0.247, 0.141, 0.086));
const vec3 HAIR[8] = vec3[8](vec3(0.106, 0.078, 0.063), vec3(0.227, 0.149, 0.094), vec3(0.353, 0.227, 0.133),
	vec3(0.482, 0.322, 0.200), vec3(0.627, 0.439, 0.247), vec3(0.788, 0.604, 0.357), vec3(0.886, 0.773, 0.549),
	vec3(0.604, 0.584, 0.565));
const vec3 CLOTH[12] = vec3[12](vec3(0.945, 0.918, 0.847), vec3(0.847, 0.788, 0.639), vec3(0.710, 0.329, 0.235),
	vec3(0.557, 0.184, 0.165), vec3(0.788, 0.541, 0.180), vec3(0.435, 0.490, 0.235), vec3(0.247, 0.420, 0.310),
	vec3(0.231, 0.431, 0.561), vec3(0.184, 0.290, 0.478), vec3(0.357, 0.290, 0.490), vec3(0.478, 0.353, 0.227),
	vec3(0.290, 0.290, 0.282));

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

vec3 unpack_rgb(float p) {
	float b = floor(p / 65536.0);
	float g = floor((p - b * 65536.0) / 256.0);
	float r = p - b * 65536.0 - g * 256.0;
	return vec3(r, g, b) / 255.0;
}

// The blaster's body and rims in the team's colour. The plain linear colour came out of the headsets' renderer as a
// deep red for Orange ("bright red edges"), because what's written here is shown as it is, so
// the team colour is lifted part of the way back toward the one people see on the boards: Orange reads orange, Blue
// a clear blue.
vec3 blaster_team(vec3 team) {
	return pow(max(team, vec3(0.0)), vec3(0.6));
}

void vertex() {
	int cls = int(UV2.x + 0.5);
	int flags = int(UV2.y + 0.5);
	int trim_i = int(floor(INSTANCE_CUSTOM.z / 16.0 + 0.001)) % 12;
	float zr = INSTANCE_CUSTOM.z - float(trim_i) * 16.0;
	int shape = int(floor(zr / 4.0 + 0.001));
	float glow = zr - float(shape) * 4.0;
	bool teamed = shape > 0;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (((flags & 1) != 0 && shape != 1) || ((flags & 2) != 0 && shape != 2)) {
		v = vec3(0.0);   // not this team's shape: collapsed, draws nothing
	}
	if ((flags & 4) != 0 && INSTANCE_CUSTOM.x > 0.5) {
		// The legs, between the hips (which stay with the torso) and the floor under the eyes now: a student who
		// crouches bends them, one standing taller than their estimate stretches them a little.
		float f = INSTANCE_CUSTOM.y * eye_rest / INSTANCE_CUSTOM.x;   // the floor, eye_rest units below the eyes
		float k = clamp((f - eye_rest + hip_rest) / hip_rest, 0.35, 1.12);
		v.y = -f + (v.y + eye_rest) * k;
	}
	if ((flags & 8) != 0) {
		// Turn about the copy's own up to face the viewer: by positions only, so it never swings with a head turn.
		vec3 to = transpose(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz) - marker_c;
		vec2 f2 = to.xz;
		float fl = length(f2);
		f2 = fl > 0.0001 ? f2 / fl : vec2(0.0, 1.0);
		vec3 ax = vec3(f2.y, 0.0, -f2.x);
		vec3 az = vec3(f2.x, 0.0, f2.y);
		vec3 d = v - marker_c;
		v = marker_c + ax * d.x + vec3(0.0, d.y, 0.0) + az * d.z;
		n = ax * n.x + vec3(0.0, n.y, 0.0) + az * n.z;
	}
	if (cls == 2 && !teamed && glow > 1.5 && v.y > hat_c.y) {
		// a hard hat on: the hair above its brim inside it
		vec3 d = (v - hat_c) / hat_r;
		float dl = length(d);
		if (dl > 1.0) {
			v = hat_c + d / dl * hat_r;
		}
	}
	VERTEX = v;
	NORMAL = n;
	v_team = COLOR;
	float look = INSTANCE_CUSTOM.w;
	int skin_i = int(mod(look, 10.0) + 0.5) % 10;
	int hair_i = int(mod(floor(look / 10.0 + 0.001), 8.0) + 0.5) % 8;
	int cloth_i = int(mod(floor(look / 80.0 + 0.001), 12.0) + 0.5) % 12;
	vec3 base = lin(unpack_rgb(UV.x));
	float tone = UV.y;
	vec3 team = COLOR.rgb;
	vec3 c = base;
	bool lit = true;
	if (cls == 1) {
		c = lin(SKIN[skin_i]) * tone;
	} else if (cls == 2) {
		c = lin(HAIR[hair_i]) * tone;
	} else if (cls == 3) {
		c = lin(CLOTH[cloth_i]) * tone;
	} else if (cls == 4) {
		c = teamed ? team * tone : lin(CLOTH[trim_i]) * tone;
	} else if (cls == 5) {
		c = teamed ? team * 1.8 + vec3(0.06) : base * 1.3;
		lit = false;
	} else if (cls == 6) {
		c = teamed ? blaster_team(team) * tone : lin(vec3(0.72, 0.75, 0.8)) * tone;
	} else if (cls == 7) {
		c = teamed ? blaster_team(team) * 0.55 : lin(vec3(0.3, 0.32, 0.36));
	} else if (cls == 8) {
		c = mix(lin(vec3(0.12, 0.13, 0.15)), team * 1.8 + vec3(0.06), clamp(glow, 0.0, 1.0)) * max(glow, 1.0);
		lit = false;
	} else if (cls == 9) {
		c = team * 1.6 + vec3(0.05);
		lit = false;
	} else if (cls == 10) {
		c = teamed ? team * 1.05 : lin(SKIN[skin_i]);
	}
	vec3 light = vec3(1.0);
	if (lit && world_lit) {
		vec3 wn = normalize(mat3(MODEL_MATRIX) * n);
		light = mix(ground_fill, sky_fill, wn.y * 0.5 + 0.5) + sun_col * max(dot(wn, sun_dir), 0.0);
	} else if (lit) {
		light = vec3(0.7 + 0.32 * max(dot(normalize(n), normalize(KEY_LIGHT)), 0.0) + 0.06 * n.y);
	}
	v_col = c * light;
}
