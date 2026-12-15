shader_type canvas_item;
uniform vec4 bounds;
uniform vec4 hair_color : source_color;
uniform vec4 clothing_color : source_color;
uniform int hair;
uniform int clothing;
uniform int skin;
uniform int face;
uniform int eyes;
uniform int facial_hair;
uniform int footwear;

void fragment(){
	vec2 p = (UV-bounds.xy)/bounds.zw;
	float x = p.x-.52;
	float y = p.y;
	if (COLOR.a>.05 && y>=0. && y<=1. && p.x>=0. && p.x<=1.) {
		vec3 c = COLOR.rgb;
		float light = clamp(dot(c,vec3(.3,.59,.11))*2.35,.23,1.7);
		bool flesh = c.r>c.g*1.18 && c.g>c.b*1.1;
		float fringe = hair==1 ? .036 : .061;
		if (hair!=4 && (y<fringe || (x<-.045 && y<(hair==3?.31:hair==2?.21:.11)))) {
			c=hair_color.rgb*light;
		} else if (y<.16 || (flesh && abs(x)>.14 && y<.55)) {
			float tone = skin==0?1.:skin==1?1.28:skin==2?1.14:skin==3?.87:skin==4?.68:.48;
			c*=tone;
			if(hair==4 && y<.06) c=vec3(.80,.57,.40)*tone*light;
			if(facial_hair>0 && y>.105 && y<.149 && x>-.038) c=mix(c,hair_color.rgb*light,facial_hair==1?.38:.85);
			if(y>.072 && y<.085 && abs(x-.04)<.013) c=eyes==2?vec3(.2,.5,.25):eyes==3?vec3(.2,.45,.7):eyes==4?vec3(.5):eyes==1?vec3(.55,.4,.18):vec3(.25,.16,.1);
			if(face>0 && y>.09 && y<.14) c*=face==1?1.09:.86;
		} else if(y<(clothing==2?.78:clothing==1?.48:.55)) {
			c=clothing_color.rgb*light;
			if(clothing==1 && (abs(abs(x)-.07)<.018 || abs(y-.42)<.015)) c=vec3(.33,.21,.13)*light;
			if(clothing==2 && abs(y-.72)<.015) c*=1.6;
		} else if(y>(footwear==0?.8:.92)) {
			c=vec3(.32,.2,.12)*light*(footwear==2?1.7:footwear==1?.65:1.);
		}
		COLOR.rgb=c;
	}
}
