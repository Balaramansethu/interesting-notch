// MemojiDancer3D.m: the owner's Memoji as a full-body 3D figure. Apple's private AvatarKit draws the real head, arms,
// hands and top; the jeans and sneakers are meshes built here. The lab (memoji-3d-lab/) compiles this same file.
#import "MemojiDancer3D.h"
#import <AppKit/AppKit.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <pwd.h>
#import <sqlite3.h>
#import <simd/simd.h>
#define SEND(R,...) ((R(*)(id,SEL,##__VA_ARGS__))objc_msgSend)
#define S(x) NSSelectorFromString(@x)
#define C(x) NSClassFromString(@x)
#define FAIL(...) @throw [NSException exceptionWithName:@"MemojiDancer3D" reason:[NSString stringWithFormat:__VA_ARGS__] userInfo:nil]

// ---- AvatarKit joints
static NSMutableDictionary*joints; // finding a joint walks the whole tree, so remember each one
static id node(id avatar,NSString*n){
  id r=joints[n]; if(!r){ r=SEND(id,id,BOOL)([avatar valueForKey:@"avatarNode"],S("childNodeWithName:recursively:"),n,YES); if(!r)FAIL(@"no joint %@",n); joints[n]=r; } return r; }
static simd_quatf quat(simd_float3 deg){ simd_float3 a=deg*(float)(M_PI/180);
  return simd_mul(simd_quaternion(a.z,(simd_float3){0,0,1}),simd_mul(simd_quaternion(a.y,(simd_float3){0,1,0}),simd_quaternion(a.x,(simd_float3){1,0,0})));}
static void turn(id avatar,NSString*joint,simd_float3 deg){ id n=node(avatar,joint);
  SEND(void,simd_quatf)(n,S("setWorldOrientation:"),simd_mul(quat(deg),SEND(simd_quatf)(n,S("worldOrientation")))); }

typedef simd_float3 V; typedef simd_float2 V2;
#define V3(...) ((V){__VA_ARGS__})

// ---- dimensions (scene units). At the hip the robe is an oval of about 11.5 x 9.6 centred on z=-1.25.
static const float HIPX=6.1,HIPY=-40,ANKX=9.1,FLOOR=-98.5,ANKH=6.0,SHOE=1.34,HEMZ=-1.25,CUT=-35.2; // ANKH in shoe units, SHOE scales it
static const float BONE=25.42; // thigh = shin
#define ANKY (FLOOR+ANKH*SHOE)
#define CUFF (ANKY+.5f)
#define KNEE V3((HIPX+ANKX)/2,(HIPY+ANKY)/2,HEMZ/2)

// ---- distance-field helpers
static float mixf(float a,float b,float t){return a+(b-a)*t;}
static float step01(float a,float b,float x){float t=simd_clamp((x-a)/(b-a),0.f,1.f);return t*t*(3-2*t);}
static float smin(float a,float b,float k){float h=fmaxf(k-fabsf(a-b),0)/k;return fminf(a,b)-h*h*k*.25f;}
static float smax(float a,float b,float k){return -smin(-a,-b,k);}
static float bump(float x,float w){return expf(-x*x/(w*w));}
static float cone(V p,V a,V b,float ra,float rb){V d=b-a;float t=simd_clamp(simd_dot(p-a,d)/simd_dot(d,d),0.f,1.f);return simd_length(p-a-d*t)-mixf(ra,rb,t);}
static float oval(float x,float z,float rx,float rz){V2 q={x/rx,z/rz};float k=simd_length(q);return k<1e-4?-fminf(rx,rz):k*(k-1)/simd_length((V2){q.x/rx,q.y/rz});}

// ---- trousers, modelled in the rest pose, in world coordinates
static float along(const float*v,float s){ // smooth profile through 6 evenly spaced values
  s=simd_clamp(s,0.f,1.f)*5; int i=MIN(4,(int)s); float t=s-i,a=v[MAX(0,i-1)],b=v[i],c=v[i+1],d=v[MIN(5,i+2)];
  return b+.5f*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*(b-c)+d-a))); }
static const float RX[]={6.1,6.15,5.6,5.25,5.05,5.1},RZ[]={7.2,6.6,5.9,5.6,5.4,5.6}; // half width and half depth, hip to cuff
static float trouserLeg(V p){ // p.x>0 is the outside of the leg
  float s=(HIPY-p.y)/(HIPY-CUFF),t=simd_clamp((HIPY-p.y)/(HIPY-ANKY),0.f,1.f);
  float x=p.x-mixf(HIPX,ANKX,t),z=p.z-mixf(HEMZ,0,t),a=atan2f(x,z),h=p.y-CUFF,k=p.y-KNEE.y;
  float r=0;
  r+=.50f*sinf(h*1.35f+1.5f*sinf(a+.6f)+.9f*p.x*.2f)*step01(13,5,h)*step01(1.4f,2.8f,h)*(.6f+.4f*cosf(a-.7f)); // cloth stacking on the shoe
  r+=.14f*step01(1.8f,1.0f,h); r-=.14f*bump(h-1.6f,.4f);                                      // turned-up hem and its seam
  r-=.26f*bump(k-.35f*x+3.0f,1.3f)*step01(.45f,.95f,cosf(a));  // soft creases on the front of the knee only: the outline of a straight leg stays unbroken
  r+=.12f*sinf(p.y*.55f+2*sinf(a))*step01(-46,-52,p.y);                                          // slow drape

  return oval(x,z,along(RX,s)+r,along(RZ,s)+r); }
static const V2 POCKET[4]={{6.2,-35},{6.7,-39.3},{8.8,-41},{13.6,-41.3}}; // curve of the pocket opening (right half; mirrored)
static float pocketLine(float x){ float lo=0,hi=1; for(int i=0;i<12;i++){float t=(lo+hi)/2,u=1-t; if(u*u*u*POCKET[0].x+3*u*u*t*POCKET[1].x+3*u*t*t*POCKET[2].x+t*t*t*POCKET[3].x<x)lo=t;else hi=t;}
  float t=lo,u=1-t; return u*u*u*POCKET[0].y+3*u*u*t*POCKET[1].y+3*u*t*t*POCKET[2].y+t*t*t*POCKET[3].y; }
static int handsIn; // bit 0 right hand, bit 1 left hand; shortcut: the pocket bulge is built into the mesh, build a second mesh if the app must switch between pockets and dancing
static float trousers(V p){
  float l=trouserLeg(p),r=trouserLeg(V3(-p.x,p.y,p.z*1.0f));
  float w=step01(-37.6f,-42,p.y),pel=oval(p.x,p.z-HEMZ,mixf(10.2f,12.0f,w),mixf(8.2f,8.6f,w));
  pel=smax(pel,-44-p.y,3);
  float d=smin(smin(l,r,1.5f),pel,1.6f),in=step01(-37.8f,-41.5f,p.y);
  d=smax(d,oval(p.x,p.z-HEMZ,mixf(10.5f,13.5f,in),mixf(p.z<HEMZ?7.2f:8.4f,11,in)),.8f); // whatever sits under the hoodie must fit inside its hem
  if(handsIn>>(p.x>0)&1&&p.y>-53){ V q=V3(fabsf(p.x),p.y,p.z); float hand=cone(q,V3(10.2,-41.3,2.5),V3(8.0,-48.5,3.0),2.7,2.0); d=fminf(d,smax(smin(hand,d,2),p.y-pocketLine(q.x)-.1f,.35f)); }
  if(p.z>0){ float x=fabsf(p.x),y=p.y+45.6f; // whisker creases fanning out from the crotch, and the fly
    for(int i=0;i<3;i++){float an=.30f+.34f*i,c=cosf(an),s=sinf(an),q=x*c+y*s; d+=.17f*bump(-x*s+y*c,.38f)*step01(1.2f,2.6f,q)*step01(8.5f,4.5f,q);}
    d+=.14f*bump(p.x,.16f)*step01(-46.5f,-45,p.y); }
  return smax(smax(d,p.y+31.5f,.6f),CUFF-p.y,1); }

// ---- low-top sneaker, ankle at the origin, toe towards +z, +x is the outside of the foot
static const float LACE0=-2.0f,LACED=.84f; enum{LACES=6};
static float upper(V p){ float Y=p.y+ANKH; V q=V3(p.x,Y,p.z);
  float d=cone(q,V3(-.25,1.45,5.9),V3(0,2.3,2.0),2.25,2.8);
  d=smin(d,cone(q,V3(0,3.0,2.0),V3(0,5.3,-1.5),2.7,2.7),2.2f); return smin(d,cone(q,V3(0,2.4,-2.6),V3(0,5.6,-1.9),2.65,2.7),1); }
static void lacing(V p,float*l,float*front){ V q=V3(p.x,p.y+ANKH-3.0f,p.z-2.0f); *l=q.y*.549f-q.z*.836f; *front=q.y*.836f+q.z*.549f; }
static float plan(V p){ V q=V3(p.x,0,p.z); return fminf(smin(cone(q,V3(-.3,0,5.9),V3(0,0,3.0),2.7,3.2),cone(q,V3(0,0,3.0),V3(.15,0,-.3),3.2,2.85),1),cone(q,V3(.15,0,-.3),V3(0,0,-2.7),3.0,2.85)); }
static float spring(float z){return .5f*step01(3.5f,8.5f,z);} // the sole lifts a little at the toe
static float heelTab(float z,float Y){return fmaxf(z+3.4f-.12f*Y,1.9f-Y);} // <0 inside
static float vamp(float z,float Y){return z+.75f*(Y-2.2f)-4.3f;}              // the seam where the toe part meets the sides
static float sneaker(V p){
  float Y=p.y+ANKH,l,front; lacing(p,&l,&front); float x=fabsf(p.x),d=upper(p);
  float top=step01(.7f,1.2f,front),in=top*step01(-2.6f,-2.2f,l);
  d+=.18f*in*step01(1.3f,1.0f,x); d-=.15f*in*step01(1.0f,1.3f,x)*step01(2.35f,2.05f,x);     // tongue well and the lace panels beside it
  d-=.10f*step01(.12f,-.12f,heelTab(p.z,Y));
  d=smax(d,Y-7.4f+.12f*p.z,.5f);                                                                // collar
  d=fminf(d,cone(V3(p.x,Y,p.z),V3(0,3,-1.4),V3(0,12,-.4),2.35f,2.5f));                          // sock, only seen when a foot lifts
  d=smax(d,1.1f-Y,.2f); float y=Y-spring(p.z),s=smax(plan(p)-.05f+.10f*bump(y-1.42f,.2f),fabsf(y-.95f)-.95f,.4f);
  return smin(d,s,.2f); }
static float laces(V p){ // straight bars, round in section, their ends dive into the side panels
  float l,front; lacing(p,&l,&front); float x=fabsf(p.x),u=upper(p)-.17f+.35f*step01(1.25f,1.8f,x),d=9; if(front<.6f)return 1;
  for(int i=0;i<LACES;i++)d=fminf(d,simd_length((V2){l-LACE0-LACED*i-p.x*.07f,u})-.27f);
  return smax(d,x-1.85f,.2f); }

// ---- mesh builder: surface nets over a distance field, then snapped to the true surface with its true normals
typedef float(*Field)(V);
typedef struct{V p,n;}Vert;
static V slope(Field f,V p,float e){ return V3(f(p+V3(e,0,0))-f(p-V3(e,0,0)),f(p+V3(0,e,0))-f(p-V3(0,e,0)),f(p+V3(0,0,e))-f(p-V3(0,0,e)))/(2*e); }
static NSData*meshField(Field f,V lo,V hi,float h,NSMutableData*idx){
  int nx=(hi.x-lo.x)/h+2,ny=(hi.y-lo.y)/h+2,nz=(hi.z-lo.z)/h+2; size_t n=(size_t)nx*ny*nz;
  float*g=malloc(n*4); int*id=malloc(n*4); NSMutableData*out=[NSMutableData new]; int count=0;
  #define AT(i,j,k) ((size_t)((k)*ny+(j))*nx+(i))
  for(int k=0;k<nz;k++)for(int j=0;j<ny;j++)for(int i=0;i<nx;i++)g[AT(i,j,k)]=f(lo+h*V3(i,j,k));
  for(int k=0;k<nz-1;k++)for(int j=0;j<ny-1;j++)for(int i=0;i<nx-1;i++){
    V sum=0; int c=0;
    for(int a=0;a<8;a++)for(int b=0;b<3;b++)if(!(a>>b&1)){ int q=a|1<<b; float u=g[AT(i+(a&1),j+(a>>1&1),k+(a>>2))],v=g[AT(i+(q&1),j+(q>>1&1),k+(q>>2))];
      if((u<0)!=(v<0)){V A=V3(a&1,a>>1&1,a>>2),B=V3(q&1,q>>1&1,q>>2);sum+=A+(B-A)*(u/(u-v));c++;} }
    id[AT(i,j,k)]=c?count++:-1; if(!c)continue;
    V p=lo+h*(V3(i,j,k)+sum/c); for(int s=0;s<2;s++){V m=slope(f,p,h*.4f);float L=simd_length_squared(m);if(L>.05f){V d=m*(f(p)/L);float q=simd_length(d);p-=q>h*.4f?d*(h*.4f/q):d;}}
    Vert v={p,simd_normalize(slope(f,p,h*.7f)+1e-6f)}; [out appendBytes:&v length:sizeof v]; }
  for(int k=1;k<nz-1;k++)for(int j=1;j<ny-1;j++)for(int i=1;i<nx-1;i++)for(int b=0;b<3;b++){
    bool in=g[AT(i,j,k)]<0; if(in==(g[AT(i+(b==0),j+(b==1),k+(b==2))]<0))continue;
    int o[3]={0,0,0},w[3]={0,0,0}; o[(b+1)%3]=1; w[(b+2)%3]=1;
    #define CELL(a,c) id[AT(i-(a)*o[0]-(c)*w[0],j-(a)*o[1]-(c)*w[1],k-(a)*o[2]-(c)*w[2])]
    int q[4]={CELL(0,0),CELL(1,0),CELL(1,1),CELL(0,1)}; if(!in){int t=q[1];q[1]=q[3];q[3]=t;}
    int t[6]={q[0],q[1],q[2],q[0],q[2],q[3]}; [idx appendBytes:t length:sizeof t]; }
  free(g); free(id); return out; }
static float crevice(Field f,V p,V n){ float o=0,w=.55f; for(float d=.5f;d<5;d*=2,w*=.6f)o+=w*fmaxf(0,d-f(p+n*d))/d; return simd_clamp(1-o,.25f,1.f); } // baked shading in folds and gaps

static id source(NSData*d,NSString*sem,int count,bool isFloat,int comps,int bytes){
  return SEND(id,id,id,long,BOOL,long,long,long,long)(C("VFXMeshSource"),S("meshSourceWithData:semantic:vectorCount:floatComponents:componentsPerVector:bytesPerComponent:dataOffset:dataStride:"),d,[@"kGeometrySourceSemantic" stringByAppendingString:sem],count,isFloat,comps,bytes,0,comps*bytes); }
static int triangles;
typedef void(^Paint)(V p,V n,V*color,V2*uv,float w[4],unsigned short b[4]);
static id buildModel(Field f,V lo,V hi,float h,id mat,Paint paint,id*weights,id*bones){
  NSMutableData*idx=[NSMutableData new]; NSData*vd=meshField(f,lo,hi,h,idx); int n=(int)(vd.length/sizeof(Vert)); const Vert*v=vd.bytes;
  NSMutableData*P=[NSMutableData dataWithLength:n*12],*N=[NSMutableData dataWithLength:n*12],*Cl=[NSMutableData dataWithLength:n*16],*T=[NSMutableData dataWithLength:n*8],*W=[NSMutableData dataWithLength:n*16],*B=[NSMutableData dataWithLength:n*8];
  for(int i=0;i<n;i++){ V c=1; V2 uv=0; paint(v[i].p,v[i].n,&c,&uv,(float*)W.mutableBytes+i*4,(unsigned short*)B.mutableBytes+i*4);
    for(int a=0;a<3;a++){((float*)P.mutableBytes)[i*3+a]=v[i].p[a];((float*)N.mutableBytes)[i*3+a]=v[i].n[a];((float*)Cl.mutableBytes)[i*4+a]=c[a];}
    ((float*)Cl.mutableBytes)[i*4+3]=1; ((V2*)T.mutableBytes)[i]=uv; }
  int tri=(int)idx.length/12; triangles+=tri;
  id el=SEND(id,id,long,long,long)(C("VFXMeshElement"),S("meshElementWithData:primitiveType:primitiveCount:bytesPerIndex:"),idx,0,tri,4);
  id model=SEND(id,id,id)(C("VFXModel"),S("modelWithSources:elements:"),@[source(P,@"Position",n,YES,3,4),source(N,@"Normal",n,YES,3,4),source(Cl,@"Color",n,YES,4,4),source(T,@"Texcoord",n,YES,2,4)],@[el]);
  [model setValue:@[mat] forKey:@"materials"];
  if(weights){*weights=source(W,@"BoneWeights",n,YES,4,4);*bones=source(B,@"BoneIndices",n,NO,4,2);}
  return model; }

// ---- cloth picture, projected from the front: u across, v down
static const float SHOEZ=6.5,SHOEW=16; // shoe picture covers z -6.5..9.5
enum{TW=1024,TH=2240}; static const float TX=16,TY=-30,TU=64; // covers x -15..15, y -30 down to about -95
static NSImage*clothImage(void){
  CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB); CGContextRef c=CGBitmapContextCreate(NULL,TW,TH,8,TW*4,cs,(CGBitmapInfo)kCGImageAlphaPremultipliedLast); unsigned char*px=CGBitmapContextGetData(c); int stride=(int)CGBitmapContextGetBytesPerRow(c);
  V base=V3(.235,.375,.585), worn=V3(.42,.565,.755), deep=base*.48f;
  float*grain=malloc(TW*TH*4); srand(7); for(int i=0;i<TW*TH;i++)grain[i]=rand()/(float)RAND_MAX-.5f;
  for(int j=0;j<TH;j++)for(int i=0;i<TW;i++){ float x=(i+.5f)/TW*2*TX-TX,y=TY-(j+.5f)/TH*TU, ax=fabsf(x), t=(HIPY-y)/(HIPY-ANKY), lx=ax-mixf(HIPX,ANKX,t), e=lx/along(RX,(HIPY-y)/(HIPY-CUFF)), h=y-CUFF;
    float thread=0; for(int q=0;q<7;q++)thread+=grain[((j+q)%TH)*TW+i]/7+grain[j*TW+(i+q)%TW]/14; // woven look: longer down than across
    float wear=.85f*bump(lx+.2f,2.3f)*(bump(y+55,7.5f)+.45f*bump(y-KNEE.y+7,5)+.35f*bump(h-10,5)+.10f);
    float pull=0; for(int q=0;q<4;q++)pull+=bump(y+44.2f+q*1.25f-.20f*(ax-3)-.10f*sinf(ax*1.3f+q),.28f)*step01(1.5f,3.5f,ax)*step01(10,6.5f,ax); // whisker fades across the hips
    float fold=.50f*bump(y-KNEE.y+3.2f-.28f*lx,2.1f)*step01(-1.0f,.3f,e)+.22f*bump(y-KNEE.y+6.4f+.30f*lx,1.6f)*step01(.7f,-.6f,e)+.30f*bump(y-KNEE.y-1.0f+.55f*lx,.9f)*step01(.4f,-.9f,e) // behind and below the knee
      +.50f*bump(h-7.6f+.18f*lx,1.3f)+.45f*bump(h-4.3f-.14f*lx,.9f)+.30f*bump(h-11.2f-.22f*lx,1.5f)*step01(.8f,-.4f,e)+.25f*bump(h-2.4f+.2f*lx,.5f); // stacked at the ankle
    float ridge=.55f*bump(y-KNEE.y+.6f-.30f*lx,1.3f)+.45f*bump(h-9.2f+.1f*lx,.9f)+.50f*bump(h-6.0f,.7f)+.40f*bump(h-3.3f,.5f); wear+=.55f*ridge*step01(1.0f,.3f,fabsf(e)); // light on top of the folds
    V k=base+(worn-base)*simd_clamp(wear+.20f*pull,0.f,1.f); k+=(deep-k)*simd_clamp(.95f*fold+0,0.f,1.f);
    k*=1+.42f*thread+.030f*sinf((i+j)*1.05f); for(int a=0;a<3;a++)px[j*stride+i*4+a]=255*simd_clamp(k[a],0.f,1.f); px[j*stride+i*4+3]=255; }
  free(grain);
  CGContextTranslateCTM(c,TW/2.0,TH); CGContextScaleCTM(c,TW/(2*TX),TH/TU); CGContextTranslateCTM(c,0,-TY); // now drawing in scene units (y up)
  V stitch=V3(.74,.63,.47),seam=base*.42f;
  void(^pen)(V,float,float,bool)=^(V g,float al,float w,bool dashed){ CGContextSetRGBStrokeColor(c,g.x,g.y,g.z,al); CGContextSetLineWidth(c,w); CGFloat d[]={.42,.20}; CGContextSetLineDash(c,0,d,dashed?2:0); };
  for(int s=-1;s<=1;s+=2){
    for(int q=0;q<3;q++){ pen(q?stitch:seam,q?.85:.95,q?.12:.26,q>0); float o=q?.10f+.27f*q:0; // pocket openings: dark edge and two stitch rows
      CGContextMoveToPoint(c,s*(POCKET[0].x-o),POCKET[0].y); CGContextAddCurveToPoint(c,s*(POCKET[1].x-o),POCKET[1].y-o*.6,s*(POCKET[2].x-o*.4),POCKET[2].y-o,s*POCKET[3].x,POCKET[3].y-o); CGContextStrokePath(c); }
    for(int side=-1;side<=1;side+=2)for(int q=0;q<2;q++){ pen(q?stitch:seam,q?.55:.35,q?.13:.16,false); bool first=true; // seams down the outside and inside of each leg
      for(float y=side>0?-42:-48;y>CUFF;y-=.5f){ float t=(HIPY-y)/(HIPY-ANKY),X=mixf(HIPX,ANKX,t)+side*along(RX,(HIPY-y)/(HIPY-CUFF))*(q?.93f:.95f); if(first)CGContextMoveToPoint(c,s*X,y);else CGContextAddLineToPoint(c,s*X,y); first=false; } CGContextStrokePath(c); }
    for(int q=0;q<2;q++){ pen(q?stitch:seam,q?.85:.6,.12,q>0); CGContextMoveToPoint(c,s*1,CUFF+1.5-q*.25); CGContextAddLineToPoint(c,s*15,CUFF+1.5-q*.25); CGContextStrokePath(c); } // cuff hem
    CGContextSetRGBFillColor(c,base.x*.8,base.y*.8,base.z*.8,1); CGContextFillRect(c,CGRectMake(s*4.2-.45,-39.1,.9,5)); pen(stitch,.8,.1,true); CGContextStrokeRect(c,CGRectMake(s*4.2-.32,-39,.64,5)); } // belt loops
  pen(seam,.95,.22,false); CGContextMoveToPoint(c,-12,-38.7); CGContextAddLineToPoint(c,12,-38.7); CGContextStrokePath(c); // lower edge of the waistband
  CGContextMoveToPoint(c,0,-38.7); CGContextAddLineToPoint(c,0,-47.5); CGContextStrokePath(c);                       // centre seam
  for(int q=0;q<2;q++){ float o=q*.28f; pen(stitch,.9,.12,true); CGContextMoveToPoint(c,2.0-o,-38.7); CGContextAddLineToPoint(c,2.0-o,-43.2); CGContextAddQuadCurveToPoint(c,1.9-o,-45.2+o,.1,-45.9+o); CGContextStrokePath(c); } // fly
  CGContextSetLineDash(c,0,NULL,0);
  CGImageRef im=CGBitmapContextCreateImage(c); NSImage*r=[[NSImage alloc]initWithCGImage:im size:NSMakeSize(TW,TH)]; CGImageRelease(im);CGContextRelease(c);CGColorSpaceRelease(cs); return r; }
static NSImage*shoeImage(void){ // seen from the side: u heel to toe, v up from the floor; multiplied by the vertex colour
  enum{W=1024,H=768}; CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB); CGContextRef c=CGBitmapContextCreate(NULL,W,H,8,W*4,cs,(CGBitmapInfo)kCGImageAlphaPremultipliedLast); unsigned char*px=CGBitmapContextGetData(c);
  for(int j=0;j<H;j++)for(int i=0;i<W;i++){ float z=(i+.5f)/W*SHOEW-SHOEZ,Y=(H-j-.5f)/H*SHOEW*H/W,e=.03f,y=Y-spring(z),hd=heelTab(z,Y),vd=vamp(z,Y); V k=1;
    #define OVER(col,dist) k+=((V)(col)-k)*step01(e,-e,dist)
    OVER(.78,hd); k*=1-.32f*bump(hd-.06f,.07f)*step01(1.6f,2,Y); k*=1-.30f*bump(vd,.10f)*step01(4.6f,4.2f,Y); k*=1-.14f*bump(vd+.32f,.05f)*step01(4.6f,4.2f,Y);
    OVER(V3(.965,.965,.96),y-1.86f); OVER(.70,fabsf(y-1.86f)-.05f); OVER(.72,fabsf(y-1.42f)-.045f);
    for(int a=0;a<3;a++)px[(j*W+i)*4+a]=255*simd_clamp(k[a],0.f,1.f); px[(j*W+i)*4+3]=255; }
  CGImageRef im=CGBitmapContextCreateImage(c); NSImage*r=[[NSImage alloc]initWithCGImage:im size:NSMakeSize(W,H)]; CGImageRelease(im);CGContextRelease(c);CGColorSpaceRelease(cs); return r; }
static NSImage*blobImage(void){ // soft round shadow
  enum{N=128}; CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB(); CGContextRef c=CGBitmapContextCreate(NULL,N,N,8,N*4,cs,(CGBitmapInfo)kCGImageAlphaPremultipliedLast); unsigned char*px=CGBitmapContextGetData(c);
  for(int j=0;j<N;j++)for(int i=0;i<N;i++){float d=hypotf(i-63.5f,j-63.5f)/63.5f;px[(j*N+i)*4+3]=255*powf(fmaxf(0,1-d*d),1.7f);}
  CGImageRef im=CGBitmapContextCreateImage(c); NSImage*r=[[NSImage alloc]initWithCGImage:im size:NSMakeSize(N,N)]; CGImageRelease(im);CGContextRelease(c);CGColorSpaceRelease(cs); return r; }

// ---- the top: hide the robe below the hip, using its own texture layout so it stays right in any pose
static float hem(V p){ float a=atan2f(p.x,p.z-HEMZ),y=p.y+36.9f,r=-.03f*y*y+.02f*sinf(a*70)*step01(1.4f,1.0f,fabsf(y)); // ribbed band
  float X=fabsf(p.x)/(10.85f+r),Z=fabsf(p.z-HEMZ)/(9.3f+r),o=(powf(powf(X,2.1f)+powf(Z,2.1f),1/2.1f)-1)*10; return smax(smax(o,-(o+1.1f),.3f),fabsf(y)-2.0f,.6f); }
static NSImage*hipMask(id mesh){
  enum{N=2048}; NSArray*src=[mesh valueForKey:@"meshSources"]; const char*ps=[[src[0] valueForKey:@"data"] bytes],*us=[[src[1] valueForKey:@"data"] bytes]; long pd=[[src[0] valueForKey:@"dataStride"] longValue],ud=[[src[1] valueForKey:@"dataStride"] longValue];
  CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB(); CGContextRef c=CGBitmapContextCreate(NULL,N,N,8,N*4,cs,(CGBitmapInfo)kCGImageAlphaPremultipliedLast); CGContextSetRGBFillColor(c,1,1,1,1); CGContextSetRGBStrokeColor(c,1,1,1,1); CGContextSetShouldAntialias(c,false); CGContextSetLineWidth(c,16);
  for(id e in [mesh valueForKey:@"meshElements"]){ if([[e valueForKey:@"bytesPerIndex"] intValue]!=4||[[e valueForKey:@"primitiveType"] intValue]!=4){FAIL(@"the outfit mesh has an unexpected layout");}
    int count=[[e valueForKey:@"primitiveCount"] intValue]; const int*sides=[[e valueForKey:@"data"] bytes],*ix=sides+count; // corner counts, then position/uv index pairs
    for(int q=0;q<count;ix+=2*sides[q],q++){ bool open=false,whole=true; for(int i=0;i<sides[q];i++){ // only the part above the CUT becomes visible
      int j=(i+1)%sides[q]; const __fp16*A=(const __fp16*)(ps+ix[2*i]*pd),*B=(const __fp16*)(ps+ix[2*j]*pd),*ua=(const __fp16*)(us+ix[2*i+1]*ud),*ub=(const __fp16*)(us+ix[2*j+1]*ud); float ya=A[1],yb=B[1];
      V2 a={ua[0],ua[1]},b={ub[0],ub[1]}; V2 out[2]; int n=0; whole&=ya>CUT; if(ya>CUT)out[n++]=a; if((ya<CUT)!=(yb<CUT))out[n++]=a+(b-a)*((CUT-ya)/(yb-ya));
      for(int m=0;m<n;m++){ if(open)CGContextAddLineToPoint(c,out[m].x*N,(1-out[m].y)*N); else CGContextMoveToPoint(c,out[m].x*N,(1-out[m].y)*N); open=true; } }
      if(open)CGContextDrawPath(c,whole?kCGPathFillStroke:kCGPathFill); } } // the stroke closes the hairline between polygons
  CGImageRef im=CGBitmapContextCreateImage(c); NSImage*r=[[NSImage alloc]initWithCGImage:im size:NSMakeSize(N,N)]; CGImageRelease(im);CGContextRelease(c);CGColorSpaceRelease(cs); return r; }

// ---- the owner's Memoji with the target's settings, changed in memory only: the saved Memoji is never written
static id loadFigure(NSData*d){
  NSError*e=nil; NSMutableDictionary*j=d?[NSJSONSerialization JSONObjectWithData:d options:NSJSONReadingMutableContainers error:&e]:nil; NSMutableDictionary*p=j[@"presets"];
  if(![p isKindOfClass:NSMutableDictionary.class])FAIL(@"the Memoji data could not be read (%@)",e);
  if(![p[@"outfit"] isEqual:@"djellaba"])FAIL(@"this figure is only fitted to the outfit \"djellaba\", and the Memoji wears \"%@\"",p[@"outfit"]); // shortcut: one outfit, model a waist per outfit to support more
  p[@"blush"]=@"none"; if([p[@"facialhair"] isEqual:@"pencil_soulPatch_shadow"])p[@"facialhair"]=@"pencil_soulPatch"; if([p[@"eyes"] isEqual:@"medium_downturned"])p[@"eyes"]=@"medium_straight"; // the owner's picture has no blush, no stubble and level eyes
  id a=SEND(id,id,NSError**)(C("AVTAvatar"),S("avatarWithDataRepresentation:error:"),[NSJSONSerialization dataWithJSONObject:j options:0 error:&e],&e);
  if(!a)FAIL(@"AvatarKit refused the Memoji: %@",e); return a; }

// ---- assembly
static id figure; static bool glow; // everything of ours hangs under figure; glow: light pool instead of a dark shadow, for black backgrounds
static id waistJoint,bone[8],shoe[2],blob[3]; // bones: pelvis, thigh/knee/shin right, thigh/knee/shin left (waist is Apple's own spine joint)
static id child(id parent){ id n=[C("VFXNode") new]; SEND(void,id)(parent,S("addChildNode:"),n); return n; }
static void walk(id n,void(^f)(id)){ f(n); for(id c in [n valueForKey:@"childNodes"])walk(c,f); }
static id clothMaterial(id avatar,id contents){ // a copy of the garment's own material, so our parts get Apple's exact shading; nil keeps its colour
  __block id m=nil; walk([avatar valueForKey:@"bodyComponentContainer"],^(id n){ if(!m&&[n valueForKey:@"model"]&&[[n valueForKey:@"name"] hasPrefix:@"outfit_"])m=[[n valueForKey:@"model"] valueForKey:@"materials"][0]; });
  if(!m){FAIL(@"the outfit has no material");}
  m=[m copy]; if(contents)[m setValue:contents forKeyPath:@"diffuse.contents"]; [m setValue:NSColor.whiteColor forKeyPath:@"ambientOcclusion.contents"]; return m; }
static void place(id n,V p,simd_quatf q){ SEND(void,V)(n,S("setPosition:"),p); SEND(void,simd_quatf)(n,S("setOrientation:"),q); }
static V side(V p,int s){return s?p:V3(-p.x,p.y,p.z);}
static void buildLegs(id a,id parent){
  id cloth=clothMaterial(a,clothImage()),rubber=clothMaterial(a,shoeImage()),rib=clothMaterial(a,nil),cord=clothMaterial(a,NSColor.whiteColor); // copied before the robe gets its mask
  [cloth setValue:[NSColor colorWithWhite:.4 alpha:1] forKeyPath:@"specular.contents"];
  NSMutableDictionary*soft=[[cloth valueForKey:@"shaderModifiers"] mutableCopy]; for(NSString*k in soft.allKeys)soft[k]=[soft[k] stringByReplacingOccurrencesOfString:@"hsv_diffuse.z * .65" withString:@"hsv_diffuse.z * .85"]; [cloth setValue:soft forKey:@"shaderModifiers"]; // lighter rims than Apple's cloth
  for(id m in @[cloth,rubber]){[m setValue:@2 forKeyPath:@"diffuse.mipFilter"];[m setValue:@8 forKeyPath:@"diffuse.maxAnisotropy"];}
  id w,b; id model=buildModel(trousers,V3(-15.5,CUFF-1,-11),V3(15.5,-30.5,8.8),.55,cloth,^(V p,V n,V*c,V2*uv,float w[4],unsigned short b[4]){ // the sides face away from the light: lift them a little
    *c=(1+.45f*step01(.55f,1.0f,fabsf(n.x)))*powf(crevice(trousers,p,n),.5f)*mixf(1,.5f,step01(-40.6f,-37.6f,p.y)); *uv=(V2){(p.x+TX)/(2*TX),(TY-p.y)/TU};
    int s=p.x>0; float waist=step01(-41,-37.8f,p.y), out=step01(0,6,fabsf(p.x)),leg=step01(mixf(-45,-37,out),mixf(-54,-50,out),p.y), t=(KNEE.y-p.y+6.5f)/13; t=simd_clamp(t,0.f,1.f);
    float web=1.6f*step01(-53,-46,p.y),side=step01(-web-.01f,web+.01f,p.x); if(leg>0&&fabsf(p.x)<web){ w[0]=1-leg;w[1]=leg*(1-side);w[2]=leg*side; b[0]=1;b[1]=2;b[2]=5; return; } // crotch: shared by both thighs
    float up=(1-t)*(1-t),mid=2*t*(1-t),down=t*t;
    if(p.y>-54){ w[0]=waist;w[1]=(1-waist)*(1-leg);w[2]=(1-waist)*leg; b[0]=0;b[1]=1;b[2]=2+3*s; }
    else { w[0]=up;w[1]=mid;w[2]=down; b[0]=2+3*s;b[1]=3+3*s;b[2]=4+3*s; } },&w,&b);
  waistJoint=node(a,@"spineFk0_JNT");
  NSColor*white=[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1]; // the target's top is a brighter white than Apple's "White"
  walk([a valueForKey:@"bodyComponentContainer"],^(id n){ for(id k in [[n valueForKey:@"model"] valueForKey:@"materials"])if([[k valueForKey:@"name"] isEqual:@"color1"]&&[[n valueForKey:@"name"] hasPrefix:@"outfit_"])[k setValue:white forKeyPath:@"diffuse.contents"]; });
  [rib setValue:white forKeyPath:@"diffuse.contents"];
  walk([a valueForKey:@"bodyComponentContainer"],^(id n){ id m=[n valueForKey:@"model"]; NSString*name=[n valueForKey:@"name"]; if(!m)return;
    if([name isEqual:@"outfit_djellaba"]){ NSMutableArray*cut=[NSMutableArray new]; NSImage*mask=hipMask([m valueForKey:@"mesh"]);
      for(id o in [m valueForKey:@"materials"]){ id k=[o copy]; [k setValue:mask forKeyPath:@"transparent.contents"]; [k setValue:@.5f forKey:@"alphaCutoff"]; [cut addObject:k]; } [m setValue:cut forKey:@"materials"]; } });
  id band=child(waistJoint); simd_float4x4 up=simd_inverse(SEND(simd_float4x4)(waistJoint,S("worldTransform"))); SEND(void,simd_float4x4)(band,S("setTransform:"),up);
  [band setValue:buildModel(hem,V3(-13,-39.6,-12),V3(13,-34.8,9.6),.33,rib,^(V p,V n,V*c,V2*uv,float w[4],unsigned short b[4]){ *c=1-.5f*step01(-37.6f,-35.6f,p.y); },NULL,NULL) forKey:@"model"];
  NSMutableArray*bones=[NSMutableArray arrayWithObject:waistJoint],*inv=[NSMutableArray new];
  V rest[7]={V3(0,HIPY,HEMZ)}; for(int s=0;s<2;s++){rest[1+s*3]=side(V3(HIPX,HIPY,HEMZ),s);rest[2+s*3]=rest[3+s*3]=side(KNEE,s);}
  for(int i=0;i<7;i++){bone[i]=child(parent);place(bone[i],rest[i],simd_quaternion(0,V3(0,1,0)));[bones addObject:bone[i]];}
  for(id n in bones){simd_float4x4 m=simd_inverse(SEND(simd_float4x4)(n,S("worldTransform")));[inv addObject:SEND(id,simd_float4x4)(NSValue.class,S("valueWithVFXMatrix4:"),m)];}
  id body=child(parent); [body setValue:model forKey:@"model"];
  id skin=SEND(id,id,id,id,id,id)(C("VFXSkinner"),S("skinnerWithBaseMesh:bones:boneInverseBindTransforms:boneWeights:boneIndices:"),[model valueForKey:@"mesh"],bones,inv,w,b);
  if(!skin){FAIL(@"the jeans could not be attached to the skeleton");} SEND(void,id)(body,S("setSkinner:"),skin);
  int cloths=triangles;
  id boot=buildModel(sneaker,V3(-4.2,-ANKH-.4,-6.2),V3(4.2,2.6,9.6),.25,rubber,^(V p,V n,V*c,V2*uv,float w[4],unsigned short b[4]){
    float l,front; lacing(p,&l,&front); float tongue=step01(1.3f,1.0f,fabsf(p.x))*step01(.7f,1.2f,front)*step01(-2.6f,-2.2f,l);
    *uv=(V2){(p.z+SHOEZ)/SHOEW,1-(p.y+ANKH)/(SHOEW*.75f)};
    *c=mixf(1,.92f,tongue)*powf(crevice(sneaker,p,n),.4f)*mixf(.5f,1,step01(.4f,-1.6f,p.y)); },NULL,NULL); // darker where the cuff covers it
  id lace=buildModel(laces,V3(-2.3,-ANKH+3,-4),V3(2.3,2.6,7.5),.15,cord,^(V p,V n,V*c,V2*uv,float w[4],unsigned short b[4]){
    *c=mixf(.62f,1,step01(.05f,.38f,upper(p)))*mixf(.5f,1,step01(.4f,-1.6f,p.y)); },NULL,NULL);
  id dot=[C("VFXMaterial") new]; [dot setValue:blobImage() forKeyPath:@"diffuse.contents"]; [dot setValue:@1 forKeyPath:@"roughness.contents"]; [dot setValue:NSColor.blackColor forKeyPath:@"specular.contents"];
  SEND(void,BOOL)(dot,S("setWritesToDepthBuffer:"),NO); SEND(void,BOOL)(dot,S("setReadsFromDepthBuffer:"),NO); // drawn first, everything else covers it
  [dot setValue:@{@"VFXShaderModifierEntryPointFragment":glow?@"_output.color.rgb = float3(0.32,0.36,0.50) * _output.color.a;":@"_output.color.rgb = float3(0.0);"} forKey:@"shaderModifiers"]; // pure black, whatever the lights do
  id disc=SEND(id,float,float,id)(C("VFXModel"),S("planeWithWidth:height:options:"),1,1,nil); [disc setValue:@[dot] forKey:@"materials"];
  for(int s=0;s<2;s++){ id n=shoe[s]=child(parent); [n setValue:boot forKey:@"model"]; [child(n) setValue:lace forKey:@"model"]; }
  for(int s=0;s<3;s++){ id n=blob[s]=child(parent); [n setValue:disc forKey:@"model"]; SEND(void,long)(n,S("setRenderingOrder:"),-5); SEND(void,BOOL)(n,S("setCastsShadow:"),NO); }
  triangles+=triangles-cloths; // the second shoe is an instance of the first
}
static void castShadow(int i,V at,float w,float d,float yaw,float alpha){ id n=blob[i];
  place(n,at,simd_mul(simd_quaternion(yaw,V3(0,1,0)),simd_quaternion((float)-M_PI_2,V3(1,0,0)))); SEND(void,V)(n,S("setScale:"),V3(w,d,1)); [n setValue:@(alpha) forKey:@"opacity"]; }
static void poseLeg(int s,V hip,V ankle,float toe,float pitch,float out,float follow){ // out: how far the knee points sideways (0 = straight ahead), follow: how much the foot turns with the shin
  // toe: turn-out in radians, pitch: toe-down in radians
  V d=ankle-hip; float L=simd_length(d),max=2*BONE-.02f; if(L>max){ankle=hip+d*(max/L);d=ankle-hip;L=max;}
  float a=L/2,h=sqrtf(fmaxf(0,BONE*BONE-a*a)); V u=d/L,pole=simd_normalize(V3(s?out:-out,0,.9f)); pole=simd_normalize(pole-u*simd_dot(pole,u));
  V knee=hip+u*a+pole*h, r0=simd_normalize(side(KNEE,s)-side(V3(HIPX,HIPY,HEMZ),s)), r1=simd_normalize(side(V3(ANKX,ANKY,0),s)-side(KNEE,s));
  simd_quatf thigh=simd_quaternion(r0,simd_normalize(knee-hip)),shin=simd_quaternion(r1,simd_normalize(ankle-knee));
  place(bone[1+s*3],hip,thigh); place(bone[2+s*3],knee,simd_slerp(thigh,shin,.5f)); place(bone[3+s*3],knee,shin);
  float yaw=s?toe:-toe; place(shoe[s],ankle,simd_mul(simd_slerp(simd_quaternion(0,V3(0,1,0)),shin,follow),simd_mul(simd_quaternion(yaw,V3(0,1,0)),simd_quaternion(pitch,V3(1,0,0))))); SEND(void,V)(shoe[s],S("setScale:"),V3(s?1:-1,1,1)*SHOE);
  float lift=fmaxf(0,ankle.y-ANKY); castShadow(s,V3(ankle.x+sinf(yaw)*1.4f,FLOOR+.05f,ankle.z+cosf(yaw)*1.4f),11+lift*.5f,18+lift*.5f,yaw,.42f/(1+lift*.25f));
}
static NSString*J[]={@"root_JNT",@"spineFk0_JNT",@"spineFk1_JNT",@"head_JNT",@"R_armUpper0_JNT",@"R_armMiddle_JNT",@"R_armLower0_JNT",@"L_armUpper0_JNT",@"L_armMiddle_JNT",@"L_armLower0_JNT",@"R_armUpper1_JNT",@"R_armLower1_JNT",@"L_armUpper1_JNT",@"L_armLower1_JNT"};
enum{NJ=14}; static simd_quatf rest[NJ]; static simd_float3 rootPos;
static V at(id a,NSString*j){ return SEND(V)(node(a,j),S("worldPosition")); }
static void swing(id a,NSString*joint,NSString*end,V target,float part){ // turn a joint so that "end" points at the target
  id n=node(a,joint); V o=at(a,joint); simd_quatf q=simd_quaternion(simd_normalize(at(a,end)-o),simd_normalize(target-o));
  SEND(void,simd_quatf)(n,S("setWorldOrientation:"),simd_mul(simd_slerp(simd_quaternion(0,V3(0,1,0)),q,part),SEND(simd_quatf)(n,S("worldOrientation")))); }
#define JN(x) [(s?@"L_":@"R_") stringByAppendingString:@x "_JNT"]
static void curl(id a,int s,float deg){ // bend every finger towards the palm
  V h=at(a,JN("hand")),m=at(a,JN("handMiddle1"))-h,across=at(a,JN("handPinky1"))-at(a,JN("handIndex1")),palm=simd_normalize(simd_cross(m,across))*(s?-1:1);
  for(NSString*f in @[@"Index",@"Middle",@"Ring",@"Pinky"])for(int i=1;i<4;i++){ id n=node(a,[NSString stringWithFormat:@"%@_hand%@%d_JNT",s?@"L":@"R",f,i]); V d=at(a,[NSString stringWithFormat:@"%@_hand%@%d_JNT",s?@"L":@"R",f,i+1])-at(a,[NSString stringWithFormat:@"%@_hand%@%d_JNT",s?@"L":@"R",f,i]);
    SEND(void,simd_quatf)(n,S("setWorldOrientation:"),simd_mul(simd_quaternion((float)(deg*M_PI/180),simd_normalize(simd_cross(d,palm))),SEND(simd_quatf)(n,S("worldOrientation")))); } }
static void placeHand(id a,int s,bool pocket){ // pocket: elbow out, wrist at the hem, fingers inside the jeans (the cloth hides them). Otherwise the arm hangs.
  V wrist=side(pocket?V3(13.6,-38.0,1.0):V3(16.4,-37,2),s),tip=side(pocket?V3(7.6,-49.2,-1.1):V3(16.8,-51,3),s),o=at(a,JN("armUpper0")),d=wrist-o; float U=simd_length(at(a,JN("armMiddle"))-o),F=simd_length(at(a,JN("hand"))-at(a,JN("armMiddle"))),L=simd_length(d);
  float k=(U*U-F*F+L*L)/(2*L),h=sqrtf(fmaxf(0,U*U-k*k)); V u=d/L,pole=side(V3(1,.1,-.2f),s); pole=simd_normalize(pole-u*simd_dot(pole,u));
  for(int pass=0;pass<2;pass++){ // second pass: the arm bows softly along its length instead of only at the elbow
    if(pass){ V e=at(a,JN("armMiddle")),axis=simd_normalize(simd_cross(e-o,wrist-e)); simd_quatf bow=simd_quaternion((float)(16*M_PI/180),axis);
      for(NSString*j in @[JN("armUpper1"),JN("armLower1")]){id n=node(a,j);SEND(void,simd_quatf)(n,S("setWorldOrientation:"),simd_mul(bow,SEND(simd_quatf)(n,S("worldOrientation"))));}
      U=simd_length(at(a,JN("armMiddle"))-o); F=simd_length(at(a,JN("hand"))-at(a,JN("armMiddle"))); k=(U*U-F*F+L*L)/(2*L); h=sqrtf(fmaxf(0,U*U-k*k)); }
    swing(a,JN("armUpper0"),JN("armMiddle"),o+u*k+pole*h,1); swing(a,JN("armMiddle"),JN("hand"),wrist,.5f); swing(a,JN("armLower0"),JN("hand"),wrist,1); }
  if(pocket){ SEND(void,V)(node(a,JN("handThumb1")),S("setScale:"),(V).05f); for(NSString*f in @[@"handIndex1",@"handMiddle1",@"handRing1",@"handPinky1"])SEND(void,V)(node(a,[NSString stringWithFormat:@"%@_%@_JNT",s?@"L":@"R",f]),S("setScale:"),(V).05f); } // folded away inside the pocket
  swing(a,JN("hand"),JN("handMiddle1"),tip,1); }
static void bodyShape(id a){ // Apple's own body morphs: straight sides instead of the default curved waist
  static const float w[5]={0,.2f,.5f,.3f,0};
  NSArray*names=@[@"variant_waist_curved",@"variant_waist_round",@"variant_armthickness",@"variant_shoulderwidth",@"variant_chest"];
  walk([a valueForKey:@"bodyComponentContainer"],^(id n){ id m=[n valueForKey:@"morpher"]; if([[n valueForKey:@"name"] isEqual:@"body"])return; /* the skin stays slim inside the robe */ for(id t in [m valueForKey:@"targets"]){ NSUInteger i=[names indexOfObject:[t valueForKey:@"name"]]; if(i!=NSNotFound)SEND(void,float,id)(m,S("setWeight:forTargetNamed:"),w[i],names[i]); } }); }
static void warmColours(id a){ // the target's skin is a warmer, cleaner yellow and its hair a lighter brown
  static const float f[6]={1,.93f,.36f,.375f,.285f,.235f}; // skin multiplier, hair colour
  NSColor*hair=[NSColor colorWithSRGBRed:f[3] green:f[4] blue:f[5] alpha:1];
  walk([a valueForKey:@"avatarNode"],^(id n){ NSString*name=[n valueForKey:@"name"]; for(id m in [[n valueForKey:@"model"] valueForKey:@"materials"]){
    if([name isEqual:@"head"]){ NSMutableDictionary*d=[[m valueForKey:@"shaderModifiers"] mutableCopy]; NSString*k=@"VFXShaderModifierEntryPointSurface",*from=@"float3 skincolor = _surface.diffuse.rgb;",*o=d[k];
      if(![o containsString:from]){continue; /* a newer macOS changed the shader: keep Apple's skin colour */}
      d[k]=[o stringByReplacingOccurrencesOfString:from withString:[NSString stringWithFormat:@"float3 skincolor = _surface.diffuse.rgb * float3(%f,%f,%f);",f[0],f[1],f[2]]]; [m setValue:d forKey:@"shaderModifiers"]; [m setValue:hair forKey:@"hair_color"]; }
    if([name isEqual:@"head"]||[name isEqual:@"body"]){ [m setValue:SEND(id,simd_float4)(NSValue.class,S("valueWithVFXFloat4:"),(simd_float4){.977f,1,.42f,0}) forKey:@"shadowhsv"]; } // lighter, more orange shade side
    if([name isEqual:@"body"]){ float g[3]={1,.6239f,.0382f}; for(int i=0;i<3;i++)g[i]=powf(g[i]*f[i],1/2.2f); [m setValue:[NSColor colorWithSRGBRed:g[0] green:g[1] blue:g[2] alpha:1] forKeyPath:@"diffuse.contents"]; }
    else if([name isEqual:@"L_eye"]||[name isEqual:@"R_eye"])for(NSString*p in @[@"diffuse.contents",@"selfIllumination.contents",@"specular.contents"])[m setValue:[NSColor colorWithSRGBRed:.10 green:.055 blue:.02 alpha:1] forKeyPath:p]; // near-black brown
    else if([name hasPrefix:@"hair_"])[m setValue:hair forKeyPath:@"diffuse.contents"]; } }); }
static void sleeves(id a){ SEND(void,V)(node(a,@"head_JNT"),S("setScale:"),(V)1.07f); // the target's shoulders and sleeves are a little fuller than Apple's
  for(NSString*j in @[@"L_shoulderFk0_JNT",@"R_shoulderFk0_JNT"])SEND(void,V)(node(a,j),S("setScale:"),(V)1.03f);
  for(NSString*j in @[@"armUpper1",@"armUpper2",@"armLower1",@"armLower2"])for(NSString*s in @[@"L_",@"R_"]){ id n=node(a,[NSString stringWithFormat:@"%@%@_JNT",s,j]); SEND(void,V)(n,S("setPosition:"),SEND(V)(n,S("position"))*.86f); } } // and the arms shorter
static void resetJoints(id a,V rootShift){ for(int q=0;q<NJ;q++)SEND(void,simd_quatf)(node(a,J[q]),S("setOrientation:"),rest[q]); SEND(void,V)(node(a,J[0]),S("setPosition:"),rootPos+rootShift); }
static void setYaw(id a,float yaw,float x){ // turns the whole figure about an upright line through x
  simd_quatf q=simd_quaternion(yaw,V3(0,1,0)); V p=V3(x,0,0),shift=p-simd_act(q,p); place([a valueForKey:@"avatarNode"],shift,q); place(figure,shift,q); }

@implementation MemojiDancer3D { id _avatar,_renderer; }

+ (NSData*)memojiOnThisMac {
  // Apple's own store cannot be used from the sandbox (its service is refused), so read the newest Memoji straight from its database, read-only.
  NSString*file=[@(getpwuid(getuid())->pw_dir) stringByAppendingPathComponent:@"Library/Application Support/Animoji/CoreDataBackend/avatars.db"];
  NSString*uri=[NSString stringWithFormat:@"file:%@?mode=ro",[file stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet]];
  sqlite3*db=NULL; sqlite3_stmt*q=NULL; NSData*d=nil;
  if(sqlite3_open_v2(uri.UTF8String,&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI,NULL)==SQLITE_OK&&sqlite3_prepare_v2(db,"select ZAVATARDATA from ZAVATAR where ZAVATARDATA is not null order by ZORDERDATE desc limit 1",-1,&q,NULL)==SQLITE_OK&&sqlite3_step(q)==SQLITE_ROW)
    d=[NSData dataWithBytes:sqlite3_column_blob(q,0) length:sqlite3_column_bytes(q,0)];
  sqlite3_finalize(q); sqlite3_close(db); return d; }

+ (instancetype)figureWithMemoji:(NSData*)data pockets:(int)pockets onBlack:(BOOL)onBlack happy:(BOOL)happy error:(NSError**)error {
  static bool used; // shortcut: the figure's parts live in file statics, so one figure per process; move them into the object if two are ever needed
  @try{ if(used)FAIL(@"only one figure per process");
    if(!dlopen("/System/Library/PrivateFrameworks/AvatarKit.framework/AvatarKit",RTLD_NOW))FAIL(@"AvatarKit is not on this Mac");
    for(NSString*c in @[@"AVTAvatar",@"AVTRenderer",@"AVTAvatarBodyPose",@"AVTAvatarPose",@"VFXCamera",@"VFXNode",@"VFXModel",@"VFXMeshSource",@"VFXMeshElement",@"VFXSkinner",@"VFXMaterial",@"VFXTransaction"])if(!NSClassFromString(c))FAIL(@"this macOS has no %@",c); // older versions draw Memoji with another engine
    if(!data)FAIL(@"no Memoji found on this Mac");
    MemojiDancer3D*me=[self new]; joints=[NSMutableDictionary new]; handsIn=pockets; glow=onBlack; triangles=0;
    id a=me->_avatar=loadFigure(data); SEND(void,NSUInteger)(a,S("setVisibleBodyParts:"),7); SEND(void)(a,S("update")); // meshes attach on update
    SEND(void,id)(a,S("setBodyPose:"),SEND(id)(C("AVTAvatarBodyPose"),S("neutralPose")));
    id r=me->_renderer=SEND(id)(C("AVTRenderer"),S("renderer")); SEND(void,id)(r,S("setAvatar:"),a); if(!r)FAIL(@"no renderer");
    id world=[r valueForKey:@"world"],root=[world valueForKey:@"rootNode"],cam=[C("VFXCamera") new],cn=[C("VFXNode") new];
    [cam setValue:@1 forKey:@"zNear"]; [cam setValue:@1000 forKey:@"zFar"]; [cn setValue:cam forKey:@"camera"]; SEND(void,id)(root,S("addChildNode:"),cn); SEND(void,id)(r,S("setPointOfView:"),cn);
    [me frameHalfHeight:onBlack?76:72 centre:onBlack?-29.5f:-32]; // the notch needs headroom for jumps and raised arms
    (void)SEND(id,CGSize)(r,S("snapshotWithSize:"),CGSizeMake(64,64)); // the first frame is a warm-up: body missing
    id face; if(happy){ id c=SEND(id,id,id)(C("AVTStickerConfiguration"),S("stickerConfigurationForMemojiInStickerPack:stickerName:"),@"posesPack",@"big_happy"); SEND(void)(c,S("loadIfNeeded")); face=[c valueForKeyPath:@"poseAnimation.staticPose"]; }
    else { face=[SEND(id)(C("AVTAvatarPose"),S("neutralPose")) copy]; for(NSString*n in @[@"eyeWide_L",@"eyeWide_R"])SEND(void,double,id)(face,S("setWeight:forBlendShapeNamed:"),.6,n); } // calm, eyes a little wider than Apple's neutral
    if(face)SEND(void,id)(a,S("setPose:"),face);
    figure=child(root); buildLegs(a,figure); bodyShape(a); warmColours(a); sleeves(a); for(int s=0;s<2;s++)if(!(handsIn>>s&1))curl(a,s,20); // once: joint turns add up
    for(int q=0;q<NJ;q++)rest[q]=SEND(simd_quatf)(node(a,J[q]),S("orientation")); rootPos=SEND(V)(node(a,J[0]),S("position"));
    [me stand:MDStandNormal bend:0]; CGImageRef first=[me newFrameWithWidth:64 height:64]; if(!first)FAIL(@"nothing was drawn"); CGImageRelease(first); used=true; return me;
  }@catch(NSException*e){ if(error)*error=[NSError errorWithDomain:@"MemojiDancer3D" code:1 userInfo:@{NSLocalizedDescriptionKey:e.reason?:e.name}]; return nil; } }

- (int)triangles { return triangles; }

- (void)frameHalfHeight:(float)half centre:(float)centre { // a gentle perspective camera at chest height: head seen straight on, shoes a little from above
  id cn=[_renderer valueForKey:@"pointOfView"]; V eye=V3(0,12,300); [[cn valueForKey:@"camera"] setValue:@(2*atanf(half/hypotf(eye.z,eye.y-centre))*180/M_PI) forKey:@"fieldOfView"];
  place(cn,eye,simd_quaternion(-atan2f(eye.y-centre,eye.z),V3(1,0,0))); }

- (void)stand:(MDStand)style bend:(float)degrees {
  id a=_avatar; bool cross=style==MDStandCrossed; V shift=V3(cross?-1.5f:0,.1f,0); float deg=M_PI/180; setYaw(a,0,0); resetJoints(a,shift);
  if(cross){ turn(a,J[1],V3(0,0,3)); turn(a,J[2],V3(0,0,-1.5f)); turn(a,J[3],V3(0,0,-4)); }
  for(int s=0;s<2;s++)placeHand(a,s,handsIn>>s&1);
  V hip=V3(shift.x,HIPY+shift.y,HEMZ),ankR=cross?V3(10.5f,ANKY+3.6f,8.5f):V3(-10.4f,ANKY,0),ankL=cross?V3(.5f,ANKY,-3):V3(8.2f,ANKY,.8f); // one foot a little wider and further back
  if(degrees>0)ankL=hip+V3(HIPX+2,-2*BONE*cosf(degrees*deg/2),4-hip.z);
  place(bone[0],hip,simd_quaternion(0,V3(0,1,0)));
  poseLeg(0,hip+V3(-HIPX,0,0),ankR,(cross?-35:31)*deg,cross?.95f:0,.5f,0); poseLeg(1,hip+V3(HIPX,0,0),ankL,31*deg,0,.5f,0);
  castShadow(2,V3(shift.x*.6f,FLOOR+.02f,-1),46,26,0,.18f); SEND(void)(C("VFXTransaction"),S("flush")); }

- (void)dance:(MDDancePose)p {
  // Distances in figure heights, angles in degrees, "L" = screen-left. The older moves are flat, so a little depth is added to all.
  float*all=(float*)&p; for(size_t i=0;i<sizeof p/sizeof*all;i++)if(!isfinite(all[i]))return; // keep the last good pose
  const float KX=105,KY=165,JUMP=120,deg=M_PI/180; id a=_avatar;
  float dx=p.pelvisX*KX,drop=p.pelvisY*(p.pelvisY>0?JUMP:KY)-1.2f; V foot[2]={V3(p.footLX*KX,ANKY+fmaxf(0,p.footLY)*JUMP,p.footLZ*KX),V3(p.footRX*KX,ANKY+fmaxf(0,p.footRY)*JUMP,p.footRZ*KX)};
  for(int s=0;s<2;s++){ float lift=foot[s].y-ANKY; if(p.footLZ==0&&p.footRZ==0)foot[s].z=lift*.35f; float side=foot[s].x-(dx+(s?HIPX:-HIPX)),reach=2*BONE-.3f; // sink rather than pull a planted foot off the floor
    drop=fminf(drop,foot[s].y+sqrtf(fmaxf(100,reach*reach-side*side-foot[s].z*foot[s].z))-HIPY); }
  for(int s=0;s<2;s++){ V h=V3(dx+(s?HIPX:-HIPX),HIPY+drop,HEMZ),d=foot[s]-h; float kick=step01(22,34,foot[s].y-ANKY)*step01(14,26,fabsf(d.x)); // a kick to the side goes out on a straight leg
    foot[s]+=(h+simd_normalize(d)*(2*BONE-1.5f)-foot[s])*kick; }
  float squat=simd_clamp(-drop,0.f,24.f),back=squat*.22f+p.bow*.14f,pitch=squat*.45f+p.bow; // hips go back and the chest comes forward, as a body does
  float hipTwist=simd_clamp((p.shoulderR-p.shoulderL)*.07f-p.pelvisX*40,-14.f,14.f),twist=simd_clamp(hipTwist+p.twist,-42.f,42.f);
  setYaw(a,0,0); resetJoints(a,V3(dx,drop,-back));
  turn(a,J[1],V3(pitch*.6f,twist*.5f,-p.lean*.6f)); turn(a,J[2],V3(pitch*.4f,twist*.5f,-p.lean*.4f)); turn(a,J[3],V3(-pitch*.7f,-twist*.75f,-p.headTilt));
  V up=V3(sinf(p.lean*deg),cosf(p.lean*deg),0),across=V3(up.y,-up.x,0); simd_quatf tw=simd_quaternion(twist*deg,V3(0,1,0));
  for(int s=0;s<2;s++){ float A=(s?p.shoulderR:p.shoulderL)*deg,T=A+(s?p.elbowR:p.elbowL)*deg,out=s?1:-1;
    float reach=s?p.reachR:p.reachL; V upper=-up*cosf(A)+across*out*sinf(A),fore=-up*cosf(T)+across*out*sinf(T);
    upper.z=.14f+.55f*fmaxf(0,-sinf(A))+.55f*reach; fore.z=.28f+1.15f*fmaxf(0,-sinf(T))+reach; // an arm crossing the body passes in front of it
    upper=simd_act(tw,simd_normalize(upper)); fore=simd_act(tw,simd_normalize(fore));
    swing(a,JN("armUpper0"),JN("armMiddle"),at(a,JN("armUpper0"))+upper,1); V e=at(a,JN("armMiddle"));
    swing(a,JN("armMiddle"),JN("hand"),e+fore,.5f); swing(a,JN("armLower0"),JN("hand"),e+fore*30,1); }
  V hip=V3(dx,HIPY+drop,HEMZ-back); place(bone[0],hip,simd_quaternion(hipTwist*.3f*deg,V3(0,1,0)));
  for(int s=0;s<2;s++){ float lift=foot[s].y-ANKY; poseLeg(s,hip+V3(s?HIPX:-HIPX,0,0),foot[s],22*deg,fminf(lift*3,30)*deg,.2f,step01(8,32,lift)*.85f); }
  castShadow(2,V3((dx+foot[0].x+foot[1].x)/3,FLOOR+.02f,-1),46,26,0,glow?.30f:.18f);
  setYaw(a,p.turn*deg,dx); SEND(void)(C("VFXTransaction"),S("flush")); }

- (CGImageRef)newFrameWithWidth:(int)w height:(int)h {
  @try{ NSImage*im=SEND(id,CGSize)(_renderer,S("snapshotWithSize:"),CGSizeMake(w,h)); return CGImageRetain([im CGImageForProposedRect:NULL context:nil hints:nil]); }@catch(NSException*e){ return NULL; } }
@end
