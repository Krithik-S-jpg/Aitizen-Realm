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

uniform vec4 anchor;
uniform vec2 sheet_size;
uniform bool back;
uniform bool bent;
uniform bool loaded;
uniform bool winter;
uniform bool summer;
uniform bool autumn;
uniform bool trade;
uniform vec4 trim : source_color;
uniform int equipment;

void fragment(){
	vec2 q = (UV-bounds.xy)/bounds.zw;
	if (all(lessThan(abs(TEXTURE_PIXEL_SIZE*sheet_size-1.0),vec2(.01))) && all(lessThan(abs(q-.5),vec2(.501)))) {
		vec2 p = ((UV-bounds.xy)*sheet_size-anchor.xy)/anchor.w;
		float y=p.y;
		float x=p.x;
		float t=x-(anchor.z-anchor.x)/anchor.w*smoothstep(.08,.39,y);
		float light=clamp(dot(COLOR.rgb,vec3(.3,.59,.11))*2.4,.22,1.65);
		bool solid=COLOR.a>.12;
		bool hand=solid && COLOR.r>.38 && COLOR.r>COLOR.g*1.27 && COLOR.g>COLOR.b*1.12 && y>.2 && y<.57 && (abs(t)>.069 || bent || loaded);
		bool cargo=loaded && solid && x>-.04 && y>.29 && y<.51;
		float waist=bent?.37:.445;
		float tone=skin==0?1.:skin==1?1.28:skin==2?1.14:skin==3?.87:skin==4?.68:.48;
		vec3 leather=vec3(.32,.19,.095);
		vec3 fabric=clothing_color.rgb;
		float edge=.045+.013*sin(x*34.)-.22*x;
		bool locks=hair==2 || hair==3;
		float length_h=hair==3?.295:.218;
		float strand=x+.037+.022*sin(y*14.)+.006*sin(y*42.)+.003*sin(y*77.);
		bool tail=locks && y>.029 && y<length_h && abs(strand)<(hair==3?.035:.019)*(smoothstep(.025,.075,y)*(1.-smoothstep(.13,length_h,y)));
		if(tail && (!solid || x<-.043)){
			COLOR=vec4(hair_color.rgb*(.75+.32*cos(strand*95.)+.19*sin(strand*712.+y*30.)+.09*cos(y*95.)),1.);
			if(hair==2 && abs(y-.102)<.007) COLOR.rgb=leather;
		} else if(solid && y<.15 && abs(x)<.094){
			if(hair!=4 && (y<(hair==1?.027:edge) || (back && y<.115) || (x<-.036 && y<.104))){
				COLOR.rgb=hair_color.rgb*light*(1.+.09*sin(x*360.+y*29.));
			} else {
				COLOR.rgb*=tone;
				if(hair==4 && (y<edge || back)) COLOR.rgb=vec3(.8,.57,.4)*tone*(.63+.4*light);
				if(!back && y>.099 && x>-.024 && facial_hair>0) COLOR.rgb=mix(COLOR.rgb,hair_color.rgb*light,facial_hair==1?.33:.82);
				if(!back && abs(y-.071)<.006 && abs(x-.031)<.009) COLOR.rgb=eyes==2?vec3(.2,.5,.25):eyes==3?vec3(.2,.45,.7):eyes==4?vec3(.5):eyes==1?vec3(.55,.4,.18):vec3(.25,.16,.1);
				if(face>0 && y>.09) COLOR.rgb*=face==1?1.09:.86;
			}
		} else if(!cargo && !hand && y>.125){
			float hem=clothing==2?(bent?.56:.758):waist+.071;
			float width=.079+max(0.,y-waist)*.25;
			bool skirt=clothing==2 && y>waist && y<hem && abs(t)<width && !bent && y<hem-.012*cos(t*31.);
			if((solid && y<hem && (abs(t)<.13 || y<.32)) || skirt){
				float shade=solid?light:.68;
				if(skirt) shade=(.77+.12*sin(t*97.+y*5.)+.08*cos(t*211.-y*9.))*(.75+smoothstep(-.15,.12,t)*.42);
				if(clothing==1 && abs(t)<.076 && y>.24) fabric=leather*1.3;
				if(trade && (abs(t+.049-.12*(y-.2))<.007 || (abs(y-.285)<.006 && abs(t)<.075))) fabric=mix(fabric,trim.rgb,.65);
				if(abs(y-waist)<.014) fabric=abs(t-.03)<.017?vec3(.8,.62,.32):leather;
				if(winter && y<.23-abs(t)*.4) fabric=vec3(.71,.62,.47)*(.95+.1*sin(t*340.));
				if(autumn && y<.178) fabric=vec3(.60,.28,.14);
				if(summer && abs(t)>.102 && y>.25) fabric=vec3(.79,.55,.38)*tone;
				if(abs(y-hem)<.012) fabric*=1.26;
				COLOR=vec4(fabric*shade,1.);
			} else if(solid && !bent && y>(footwear==0?.81:.93)) COLOR.rgb=leather*light*(footwear==2?1.7:footwear==1?.65:1.);
			if(equipment>0 && !bent && y>.31 && y<.56){
				vec2 b=vec2(t+.075,y-.425);
				if(equipment==1 && abs(b.x)<.04-b.y*.14 && abs(b.y)<.043) COLOR=vec4(vec3(.57,.38,.18)*(.8+.14*sin(y*320.)+.1*cos(b.x*330.)-.25*sin(b.x*45.)),1.);
				if(equipment>1 && abs(b.x+b.y*.22)<.012) COLOR=vec4(leather,1.);
				if(equipment==2 && abs(b.y+.081-b.x*b.x*6.)<.012 && abs(b.x)<.06) COLOR=vec4(.48,.49,.46,1.);
				if(equipment==3 && abs(b.y+.076)<.03-b.x*.2 && abs(b.x)<.035) COLOR=vec4(.5,.48,.43,1.);
			}
		}
	}
}
