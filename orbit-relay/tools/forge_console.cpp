// Bake the lighting of the HD console once, without an Android runtime dependency.
// From orbit-relay: c++ -std=c++17 -O3 tools/forge_console.cpp -lzstd -o /tmp/forge
// /tmp/forge data/cockpit/titanium.bin
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <vector>
#include <zstd.h>

namespace {
using namespace std;
constexpr double tau = 6.283185307179586;
constexpr int scale = 2, width = 1280 * scale, height = 328 * scale;
struct RGB {
    double r, g, b;
    RGB operator+(RGB v) const { return {r+v.r,g+v.g,b+v.b}; }
    RGB operator*(double k) const { return {r*k,g*k,b*k}; }
};
constexpr RGB steel{.79,.9,1}, pale{.95,.985,1}, aqua{.25,.84,1}, cyan{.12,.95,1},
              red{1,.128,.03}, flame{1,.4,.13}, amber{1,.68,.26};
double sat(double x) { return clamp(x,0.,1.); }
double sq(double x) { return x*x; }
double beam(double x, double spread) { return exp(-sq(x/spread)); }
double line(double dist, double width=.75) { return sat(1.0+(width-abs(dist)-.25)*2); }
double edge(double dist) { return sat(.5+2*dist); }
double tile(double x,double step) { return abs(remainder(x, step)); }
RGB mix(RGB a,RGB b,double u) { return a*(1-u)+b*u; }
double corner(double x,double y,double w,double h,double radius) {
    double dx=abs(x)-w+radius,dy=abs(y)-h+radius;
    return radius-min(0.,max(dx,dy))-sqrt(sq(max(0.,dx))+sq(max(0.,dy)));
}
double noise(int x, int y) {
    unsigned v=unsigned(x)*0x4fe9a29bU+unsigned(y)*0xab3f1185U;
    v=(v^(v>>16))*0x7feb352dU;
    v=(v^(v>>15))*0x846ca68bU;
    return double(v^(v>>16))/4294967296.-.5;
}
double grain(double x, double y) {
    return 7*noise(int(2*x),int(2*y))+5*noise(int(x/13),int(y*2))+3*noise(int(x/4),int(y));
}
// Anodised edges catch a narrow skylight along the upper lip.
RGB groove(RGB c, double d, double n) {
    c=c*(1-.46*beam(d,2.1));
    return c+steel*(line(d+1.25,.45)*(20-20*n)+line(d-1.2,.35)*(12+12*n));
}
RGB fastener(double x,double y,double tilt) {
    double r=hypot(x,y), n=(-x-y)/max(1.,r);
    double v=8+line(r-3.7,.42)*(25-22*n)+line(r-2.7,.4)*(52+30*n);
    v+=(47+16*n)*edge(2.5-r);
    v*=1-.88*line(x*cos(tilt)+y*sin(tilt),.56)*edge(2.04-r);
    return steel*v;
}
RGB scanner(double x,double y) {
    // Physical elliptical glass, separate from the live contacts and roll marks.
    double u=x/171, v=y/32.5, r=hypot(u,v), a=atan2(u,-v);
    double s=(r-1)*32.5;
    double nd=(-u*.27-v*.96)/max(r,.02);
    double metal=18+16*nd+52*beam(s-3,1)*(1+nd)+18*beam(s-7.5,.75)*(1-nd);
    if(s>7) metal*=.4;
    RGB c=steel*metal+red*(32*beam(s-1.3,1.8)+4*beam(s-3,7));
    if(r>1.09) return c;
    double t=tile(a,tau/12), radial=tile(r,.25)*32.5;
    double tick=tile(a,tau/96);
    double light=15+20*(1-sat(r))+23*beam(s,3);
    light+=32*beam(radial,1.6)+75*line(radial,.31);
    light+=(line(t*116*r,.45)*65+beam(t*116*r,2)*29)*edge(r*14-1);
    light+=42*line(tile(a,tau/4)*112*r,.64);
    light+=135*edge(r*32-29.7)*line(tick*104,.61);
    light+=66*edge(r*32-28.0)*line(tile(a,tau/24)*112,1.04);
    light+=95*line(s+.33,.52)+38*beam(s,2);
    light+=21*line(r*32-4,.44)+5*cos(y*3.1);
    light*=1-.45*edge(s);
    RGB inside=RGB{10,3,7}+red*light+flame*max(light-167.,0.)*.65;
    inside=inside+steel*((13+12*beam(x+52,56))*beam(y+23+.00039*x*x,4.0));
    return mix(inside,c,edge(s-1.05));
}
RGB deck(double x,double y) {
    double g=grain(x,y), nd=(80.-y)*.011;
    double base=42+g+12*nd+15*beam(y-8,20)+15*beam(x-560,300);
    base+=8*cos(.009*x-.3)+4*cos(.027*x+y*.006)+4*beam(y-154,5);
    RGB c=steel*base+RGB{0,2,6};
    // Extruded top edge and parallel sills tapering around the switches.
    double arc=10+sq(x-601)*.00029;
    if(x>227 && x<981) {
        double rib=y-arc;
        c=groove(c,rib+3,1);
        c=groove(c,rib-68,-1);
        if(rib>-3 && rib<68) c=c*(.2+.22*beam(rib,4));
        if(rib>66) c=c*(1-.54*beam(rib-66,8));
        if(rib< -5 && y>8) {
            double channel=min(arc-6-y,y-8);
            c=groove(c,channel,-1);
            if(channel>1) {
                double d=tile(x+(x<601 ? .54 : -.54)*y,8);
                c=steel*(11+g*.38+12*line(d-2,1.4)+42*line(d-3,.6));
                if(channel<2) c=c*.5;
            }
        }
    }
    if(y<6) c=steel*(12+g+line(y-1,.6)*90+line(y-2.15,.85)*37+line(y-5,.38)*40);
    if(y>163) c=steel*(11+line(y-164,.59)*50+g*.5);
    for(double seam:{158.,227.,980.,1043.}){
        if(seam==1043 && y>78) continue;
        c=groove(c,abs(x-seam)-.6,.6);
    }
    if(x>980) c=groove(c,abs(y-79)-.7,.8);
    if(x>981 && x<1043 && y>7 && y<78) {
        double d=corner(x-1012,y-42,28,33,5);
        c=mix(groove(c,d,1),RGB{5,12,17}+steel*(5*beam(d-2,.9)),edge(d));
    }
    if(x>394 && x<782 && y>73) {
        double r=hypot((x-588)/171,(y-123)/32.5);
        c=mix(c,scanner(x-588,y-123),edge((1.129-r)*42));
        if(r>1.12) c=c+red*(19*beam(r-1.1,.14));
    }
    // Top corner and deck fasteners, indexed hazard bars beside the scanner.
    for(double px:{10.,148.,239.,965.}) {
        if(abs(x-px)>4) continue;
        for(double py:{14.,154.}) {
            if(px>200 && py>100) continue;
            if(abs(y-py)<4) c=fastener(x-px,y-py,px*.325+py);
        }
    }
    if(x>779 && x<830 && y>90 && y<109) {
        double slope=x+.55*(y-101);
        if(slope>784 && slope<825 && y>99 && y<106)
            c=mix(c,amber*190,edge(2-tile(slope,8)));
    }
    // Recessed roll rail.
    double dx=x-314, dy=y-142;
    if(abs(dx)<86 && abs(dy)<27) {
        double d=corner(dx,dy,81,18,6);
        c=mix(groove(c,d,-dy/19),steel*(12+g*.27+nd*2),edge(d));
        if(abs(dx)<72) {
            c=c+steel*(line(dy-1.5,.72)*34+line(dy+1.5,.6)*12);
            double grad=tile(dx,15);
            c=c+(abs(dx)<1?aqua:steel)*((abs(dx)<1 ? 206 : 128)*line(grad,.64)*edge(12-abs(dy))*edge(abs(dy)-4));
            c=c+steel*(80*line(tile(dx,7.5),.44)*edge(7-abs(dy))*edge(abs(dy)-4));
        }
    }
    return c;
}
struct Sample { RGB c; double alpha; };
Sample helm(double x,double y) {
    double r=hypot(x,y), a=atan2(x,-y);
    double n=(-x*.44-y*.9)/max(r,.1);
    double machined=cos(3*a+.8)+.6*cos(6*a-.74)+.33*cos(11*a);
    double g=grain(x,y);
    double m=13+g+line(r-69,.46)*(50-38*n)+line(r-67,.62)*(110+94*n);
    if(r<66.6 && r>60) m+=63+17*machined+32*n+20*beam(r-65,.8);
    m+=line(r-61,.46)*(68+34*n);
    RGB c=steel*m;
    if(r<59) {
        double t=tile(a,tau/4);
        double value=9+11*beam(r,31)+4*n+g*.44+line(r-39,.6)*29+line(r-22,.42)*19;
        value+=line(tile(a,tau/8)*r,.33)*(r<40?18:0);
        value+=line(tile(a,tau/64)*r,.66)*(r>51?106:0);
        value+=line(tile(a,tau/16)*r,.88)*(r>46?111:0);
        c=steel*value+RGB{0,4,8};
        if(t<.12 && r<43 && r>35) c=c+aqua*(180*edge(.65-(43-r)*.077-t*5));
        c=c+cyan*(48*beam(r-55,5)+line(r-56,.78)*156)*edge(15-t*22);
        if(t<.042 && r>47) c=c+cyan*165;
    }
    return {c,edge(70-r)};
}
Sample grip(double x,double y,bool slider) {
    double radius=slider?17.:21.;
    double r=slider?radius-corner(x,y,12,15,4):hypot(x,y);
    double n=(-x*.5-y*.86)/max(.2,hypot(x,y)), d=radius-r;
    double g=grain(x,y);
    RGB c=steel*(12+g+line(d-1.5,.72)*(82+52*n));
    if(d>2) c=steel*(14+g+(85+47*n)*beam(d-3.6,2.4));
    if(d>6) {
        double z=sat((d-6)/(radius-6));
        c=red*(92+117*z+24*n+g+45*beam(d-7,.7))+flame*(36*z);
        c=c+pale*(76*beam(x+4,7)*beam(y+7,2.6)+90*beam(x+7,1.6)*beam(y+6,1.2));
        if(slider) c=c+flame*75;
    }
    return {c,edge(d)};
}
Sample cap(double x,double y,int layer) {
    // A diffuse raised bezel, depressed bezel and tintable light guide.
    bool pushed=layer==1;
    double d=corner(x,y,43,37,8);
    double n=clamp(-y*.035,-1.,1.);
    double g=grain(x,y);
    double glass=beam(y+19+x*.08,14);
    if(layer==2) {
        double l=corner(x,y-26,15,1.32,1.25);
        double a=beam(d-5.8,1.0)*.91+beam(d-6,4)*.26+.2*beam(y-17,18);
        return {pale*255, sat(a*edge(d-1)+edge(l)+.47*beam(min(l,0.),4.6))};
    }
    double v=9+g*.6+line(d-.58,.54)*(39-23*n);
    if(d>2.4) {
        v=34+g+27*n+beam(d-4.1,1.8)*(56+39*n)+line(d-3.6,.54)*(50+46*n);
        if(pushed) v=12+g+11*beam(d-4,2);
    }
    if(d>7) {
        v=24+g*.76+6*n+13*glass+line(d-8,.4)*(13-9*n);
        if(y< -13+x*.095) v+=4;
        if(pushed) v=14+v*.45;
        double l=corner(x,y-26,15,1.6,1.4);
        v+=(6-v)*edge(l)+21*line(l+1,.49);
    }
    return {steel*v+RGB{0,1.8,4.3},edge(d+1)};
}
Sample sample(double x,double y) {
    if(y<168) return {deck(x,y),1};
    if(x<156) return helm(x-80,y-248);
    if(x<213) return grip(x-186,y-204,false);
    if(x<277) return grip(x-242,y-204,true);
    if(x>=300 && x<600 && y<264) {
        int layer=int(x/100)-3;
        return cap(x-350-100*layer,y-220,layer);
    }
    // Soft-edged sweep texture, rotated in the instrument plane at runtime.
    if(x>=608 && x<752 && y>=176 && y<320) {
        double u=x-680, v=y-248, r=hypot(u,v);
        double angle=atan2(-v,u);
        double opacity=(angle<0 ? 0 : .35*exp(-angle*3.1))+.45*beam(angle,.026);
        return {RGB{255,86,37},opacity*sat(r/19)*edge(71-r)};
    }
    return {{0,0,0},0};
}
}
int main(int argc, char **argv) {
    if(argc!=2) { cerr<<"Expected path for titanium.bin\n"; return 1; }
    vector<uint8_t> pixels;
    pixels.reserve(width*height*4);
    for(int y=0;y<height;y++) for(int x=0;x<width;x++) {
        Sample p=sample((x+.5)/scale,(y+.5)/scale);
        for(double v:{p.c.r,p.c.g,p.c.b,p.alpha*255})
            pixels.push_back(uint8_t(clamp(round(v),0.,255.)));
    }
    vector<char> buf(ZSTD_compressBound(pixels.size()));
    size_t bytes=ZSTD_compress(buf.data(),buf.size(),pixels.data(),pixels.size(),19);
    if(ZSTD_isError(bytes)) return 1;
    ofstream output(argv[1],ios::binary);
    output.write(buf.data(),bytes);
    cout<<bytes<<" bytes\n";
    return output ? 0 : 1;
}
