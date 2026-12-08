#!/usr/bin/perl
# Post-build step for GeoMaler (pcgeos-1-sdk-v2, ensemble12 backend), after
# the PDF-Betrachter:
#  * menu "Datei" (Neu, Oeffnen, Speichern, Speichern unter, Info; Motif adds
#    Verlassen) and menu "Hilfe" in the interface block (resource 3)
#  * view grows with the window
#  * application icon (moniker list + six bitmap resources)
# usage: postbuild.pl in.geo out.geo icon_dir width height
use strict; use warnings;
use lib (($ENV{SDK} || "../pcgeos-1-sdk-v2") . "/tools/lib");
use PCGEOS::Geos1::Format qw(from_bytes);
use PCGEOS::Geos1::Writer qw(build_geode);
use PCGEOS::Ensemble12::Objects qw(object_block text_moniker SAME_BLOCK);
my ($in,$out,$dir,$w,$h)=@ARGV; die "usage\n" unless $h;
sub slurp {open my $f,'<:raw',$_[0] or die "$_[0]: $!"; local $/; <$f>}
sub set16 {my ($r,$at,$v)=@_; substr($$r,$at,2)=pack('v',$v)}
sub base {my ($ord,%o)=@_; pack('v14',0x3000,$ord,0,8,0,0,@{$o{sibling}//[0,0]},@{$o{child}//[0,0]},$o{moniker}//0,$o{accel}//0,$o{hints}//0,$o{states}//0xc000)}
sub moniker {my ($text,$mn)=@_; pack('vvCC',1,0,0,$mn//0xff).$text."\0"}
my $g=from_bytes(slurp($in),$in);
my @res=map {{data=>$_->{data},flags=>$_->{flags},relocations=>[map {[$_->{info},$_->{extra},$_->{offset}]} @{$_->{relocations}}]}} @{$g->{resources}};
die "expected the 5 ensemble12 resources\n" unless @res==5;
# the method table (0x52 + 6 per method) must end before the variables at 0xB2
my $nm=ord(substr($res[1]{data},0x46,1));
die "too many methods ($nm): method table would overlap the variables at 0xB2\n" if 0x52+6*$nm>0xB2;

# ---- own Vis class (subclass of VisContentClass = UI export A3h), as in
# GWTEST after KIDSDRAW.GEO: superclass, 4, method count, instance size 56h,
# 0,0,0, flags 0300h, messages, handlers (offset, code resource 2).
use constant VIS_CLASS=>0x100;
my $code=$res[2]{data}; my $vt=index($code,'G1VISCLS'); die "G1VISCLS table missing\n" if $vt<0;
my $vn=unpack('v',substr($code,$vt+8,2)); my @vm=unpack("v$vn",substr($code,$vt+10,2*$vn)); my @vh=unpack("v$vn",substr($code,$vt+10+2*$vn,2*$vn));
{ my $dg=$res[1]{data}; die "DGROUP must be 256 bytes\n" unless length($dg)==0x100;
  my $cls=pack('v9',0xa3,0xa3,4,$vn,0x56,0,0,0,0x0300).pack("v$vn",@vm);
  my @rel=([0x11,0,VIS_CLASS],[0x12,0,VIS_CLASS+2]);
  for my $i (0..$vn-1) { push @rel,[0x22,0,VIS_CLASS+length($cls)+2]; $cls.=pack('vv',$vh[$i],2); }
  $cls.="\0" x ((16-length($cls)%16)%16);
  $res[1]{data}=$dg.$cls; push @{$res[1]{relocations}},@rel;
  # DGROUP+14h = bottom of the process stack = end of the initialized data;
  # left at 100h, the stack would run over the class -> "bad handle"
  substr($res[1]{data},0x14,2)=pack('v',length($res[1]{data})); }
# the object: instance data as KIDSDRAW's drawing content (92 bytes), our class
# (6001h,0 = export 0), view link -> chunk 28h of resource 3, bounds larger
# than any screen (the view does not grow beyond what the object reports)
my $inst=pack('H*','01600000060000000000f3018f01d878f000000000000000000000000000000000020000000000000046000d1000000000000000000000000000aa00a900000000000000ac00ab00000000000000b200b100000000000000b400b300');
{ my $at=index($inst,pack('vv',0x46,0x100d)); die "view link not found\n" if $at<0; substr($inst,$at,4)=pack('vv',0x28,0x1003);
  substr($inst,10,4)=pack('vv',3999,2999); }
my $title=$g->{long_name}; my $token=pack('H*',substr($g->{token_hex},0,8));

# ---- interface block as the SDK builds it (checked) ----
my ($primary_h,$title_h,$view_h,$app_h)=(0x24,0x26,0x28,0x24);
my $primary=base(88,sibling=>[$app_h|1,0x1004],child=>[$view_h,SAME_BLOCK],moniker=>$title_h)."\0" x 5;
set16(\$primary,0x1c,0x22); set16(\$primary,0x1e,0x80);
my $mkview=sub {my $sib=shift; my $v=base(75,sibling=>$sib); $v.="\0" x (71-length($v));
  my %f=(0x20=>1,0x24=>1,0x2a=>15,0x2e=>0x8000,0x32=>$w,0x34=>$h,0x36=>$w,0x38=>$h,0x3a=>10,0x3c=>10,0x3e=>20,0x40=>15,0x44=>0x1000);
  set16(\$v,$_,$f{$_}) for keys %f; substr($v,0x46,1)=pack('C',1); $v};
my $check=object_block(3,{$primary_h=>[$primary,3],$title_h=>[text_moniker($title),2],$view_h=>[$mkview->([$primary_h|1,SAME_BLOCK]),7]},6);
die "interface block differs from the SDK build - layout assumption broken\n" unless $check eq $res[3]{data};

# ---- menus ----  GEOS 1 character set: 0x85 = O-umlaut
my %chunks=($primary_h=>[$primary,3],$title_h=>[text_moniker($title),2]);
my ($fm,$fm_m,$fm_hints)=(0x2a,0x2c,0x2e);
my @items=(['Neu',0x0c00],["\x85ffnen\xc9",0x0c01],['Speichern',0x0c02],["Speichern unter\xc9",0x0c03],["Info \x9fber GeoMaler",0x0c05]);
# menu "Ansicht": raster, fit to the window
my @vitems=(['Raster ein/aus',0x0c06],['Ans Fenster anpassen',0x0c07]);
# menu "Bearbeiten": undo
my $em=0x30+4*@items; my ($em_m,$em_hints,$et,$et_m)=($em+2,$em+4,$em+6,$em+8);
my $vm=$em+10; my ($vm_m,$vm_hints)=($vm+2,$vm+4);
my $vt0=$vm+6;
my $hm=$vt0+4*@vitems; my ($hm_m,$hm_hints,$ht,$ht_m,$vh)=($hm+2,$hm+4,$hm+6,$hm+8,$hm+10);
$chunks{$view_h}=[$mkview->([$fm,SAME_BLOCK]),7];
# hint 0x4047: group belongs in the file menu; 0x4005/6/7 menu form
$chunks{$fm}=[base(80,sibling=>[$em,SAME_BLOCK],child=>[0x30,SAME_BLOCK],hints=>$fm_hints).pack('C',2),3];
$chunks{$fm_m}=["\0",2]; $chunks{$fm_hints}=[pack('v8',0x4005,4,0x4047,4,0x4006,4,0x4007,4),2];
for my $i (0..$#items) {
  my ($label,$msg)=@{$items[$i]}; my $th=0x30+4*$i; my $mh=$th+2;
  my $sib=$i<$#items ? [$th+4,SAME_BLOCK] : [0,SAME_BLOCK];   # last: the info group
  $chunks{$th}=[base(68,sibling=>$sib,moniker=>$mh,states=>0xc004).pack('vvv',0,0x1000,$msg),7];   # output = own process
  $chunks{$mh}=[moniker($label,0),2];
}
$chunks{$em}=[base(80,sibling=>[$vm,SAME_BLOCK],child=>[$et,SAME_BLOCK],moniker=>$em_m,hints=>$em_hints).pack('C',2),3];
$chunks{$em_m}=[moniker('Bearbeiten',0),2]; $chunks{$em_hints}=[pack('vv',0x4005,4),2];
$chunks{$et}=[base(68,sibling=>[0,SAME_BLOCK],moniker=>$et_m,states=>0xc004).pack('vvv',0,0x1000,0x0c08),7];
$chunks{$et_m}=[moniker("R\x9fckg\x8angig  (U)",0),2];
$chunks{$vm}=[base(80,sibling=>[$hm,SAME_BLOCK],child=>[$vt0,SAME_BLOCK],moniker=>$vm_m,hints=>$vm_hints).pack('C',2),3];
$chunks{$vm_m}=[moniker('Ansicht',0),2]; $chunks{$vm_hints}=[pack('vv',0x4005,4),2];
for my $i (0..$#vitems) {
  my ($label,$msg)=@{$vitems[$i]}; my $th=$vt0+4*$i; my $mh=$th+2;
  my $sib=$i<$#vitems ? [$th+4,SAME_BLOCK] : [$vm|1,SAME_BLOCK];
  $chunks{$th}=[base(68,sibling=>$sib,moniker=>$mh,states=>0xc004).pack('vvv',0,0x1000,$msg),7];
  $chunks{$mh}=[moniker($label,0),2];
}
$chunks{$hm}=[base(80,sibling=>[$primary_h|1,SAME_BLOCK],child=>[$ht,SAME_BLOCK],moniker=>$hm_m,hints=>$hm_hints).pack('C',2),3];
$chunks{$hm_m}=[moniker('Hilfe',0),2]; $chunks{$hm_hints}=[pack('vv',0x4005,4),2];
# real help window as in GeoZeit (AMATEUR.GEO): the menu item is a dialog
# (GenInteraction 0x42) with a GenTextDisplay and a bar of buttons
my %H; { my $c=$vh+2; $H{$_}=($c+=2)-2 for qw(dlgh text texth txt crun cel prun pel bar barh up upm dn dnm cl clm); }
die sprintf("gen_helptext chunk numbers differ: build.sh must call gen_helptext.py %x %x\n",$H{cel},$H{pel}) unless $H{cel}==0x72 && $H{pel}==0x76;
$chunks{$ht}=[base(80,sibling=>[$hm|1,SAME_BLOCK],child=>[$H{text},SAME_BLOCK],moniker=>$ht_m,hints=>$H{dlgh}).pack('C',0x42),3];
$chunks{$ht_m}=[moniker('Hilfe zu GeoMaler',0),2];
$chunks{$H{dlgh}}=[pack('v8',0x4041,0x10,0x10c7,0x1081,0,0,0x8300,0x8300),2];
$chunks{$H{text}}=[base(85,sibling=>[$H{bar},SAME_BLOCK],hints=>$H{texth}).pack('v10',$H{txt},$H{crun},$H{prun},0,0,0x00c2,0xffff,0,0x01c0,16).pack('CC',0x22,0xc2),3];
$chunks{$H{texth}}=[pack('v4',0x4200,8,0x600f,0),2];
$chunks{$H{$_}}=[slurp("out/help_$_.bin"),2] for qw(txt crun cel prun pel);
$chunks{$H{bar}}=[base(80,sibling=>[$ht|1,SAME_BLOCK],child=>[$H{up},SAME_BLOCK],hints=>$H{barh}).pack('C',0x82),3];
$chunks{$H{barh}}=[pack('vv',0x4042,4),2];
$chunks{$H{up}}=[base(68,sibling=>[$H{dn},SAME_BLOCK],moniker=>$H{upm}).pack('vvv',$H{text},SAME_BLOCK,0x226b),3];
$chunks{$H{upm}}=[moniker('Seite hoch',0xff),2];
$chunks{$H{dn}}=[base(68,sibling=>[$H{cl},SAME_BLOCK],moniker=>$H{dnm}).pack('vvv',$H{text},SAME_BLOCK,0x226c),3];
$chunks{$H{dnm}}=[moniker('Seite runter',0xff),2];
# ESC closes the help window: moniker byte 0xFE marks the cancel button (as
# the Resource Editor sets it) plus the ESC accelerator 0x0F1B - as in GeoZeit
$chunks{$H{cl}}=[base(68,sibling=>[$H{bar}|1,SAME_BLOCK],moniker=>$H{clm},accel=>0x0f1b,states=>0xc080).pack('vvv',0,0,0),3];
$chunks{$H{clm}}=[moniker("Schlie\xa7en",0xfe),2];
# view grows with the window (hints 0x4015/0x4014)
{ my $v=$chunks{$view_h}[0]; set16(\$v,0x36,10000); set16(\$v,0x38,10000); set16(\$v,0x18,$vh);
  set16(\$v,0x42,0x22); set16(\$v,0x44,0x100b);   # output: our Vis object (chunk 22h, resource 11)
  set16(\$v,0x2e,0xd010);   # view attributes as PUZZLE: needed for the mouse grab
  $chunks{$view_h}[0]=$v; }
$chunks{$vh}=[pack('v4',0x4015,4,0x4014,4),2];
# ---- menu Bearbeiten: Ausschneiden, Kopieren, Einfuegen, Alles markieren ----
my $c=$H{clm}+2;
# no accelerators: those of GeoWrite (Umsch+Entf 9F9Ah, Strg+Einfg AF98h,
# Umsch+Einfg 9F98h) did not reach the triggers
my @eitems=(['Ausschneiden',0x0c09,0],['Kopieren',0x0c0a,0],["Einf\x9fgen",0x0c0b,0],['Alles markieren',0x0c0c,0]);
my $e0=$c;
for my $i (0..$#eitems) {
  my ($label,$msg,$acc)=@{$eitems[$i]}; my $th=$c+4*$i; my $mh=$th+2;
  my $sib=$i<$#eitems ? [$th+4,SAME_BLOCK] : [$em|1,SAME_BLOCK];
  $chunks{$th}=[base(68,sibling=>$sib,moniker=>$mh,accel=>$acc,states=>0xc004).pack('vvv',0,0x1000,$msg),7];
  $chunks{$mh}=[moniker($label,0),2];
}
$c+=4*@eitems;
{ my $t=$chunks{$et}[0]; set16(\$t,12,$e0); $chunks{$et}[0]=$t; }
# ---- "Info \x9fber GeoMaler", taken over from GeoZeit 1.4 / BeispielApp ----
# GenSummons (84) in an invisible group (0x0C) at the end of the Datei menu;
# GeoWorks centres it. Inside a GenView of fixed size (output = process;
# app/info.inc paints the centred text and the JME logo) and the reply bar
# with OK (default 0x4003, state 0x80 closes, moniker byte 0xFE + accelerator
# 0x0F1B = ESC).
my ($iw,$ih)=(360,300);
my %I; $I{$_}=($c+=2)-2 for qw(grp dlg dlgm dlgh iview bar barh ok okm okh);
die sprintf("info dialog is chunk %x: I_DLG in app/info.inc must match\n",$I{dlg}) unless $I{dlg}==0x9a;
$chunks{$I{grp}}=[base(80,sibling=>[$fm|1,SAME_BLOCK],child=>[$I{dlg},SAME_BLOCK]).pack('C',0x0c),3];
$chunks{$I{dlg}}=[base(84,sibling=>[$I{grp}|1,SAME_BLOCK],child=>[$I{iview},SAME_BLOCK],moniker=>$I{dlgm},hints=>$I{dlgh}).pack('C12',0x62,(0)x10,0x80),3];
$chunks{$I{dlgm}}=[moniker("Info \x9fber GeoMaler",0xff),2];
$chunks{$I{dlgh}}=[pack('v4',0x401d,4,0x402a,4),2];
{ my $v=$mkview->([$I{bar},SAME_BLOCK]); set16(\$v,$_,$iw) for 0x32,0x36; set16(\$v,$_,$ih) for 0x34,0x38; $chunks{$I{iview}}=[$v,7]; }
$chunks{$I{bar}}=[base(80,sibling=>[$I{dlg}|1,SAME_BLOCK],child=>[$I{ok},SAME_BLOCK],hints=>$I{barh}).pack('C',0x02),3];
$chunks{$I{barh}}=[pack('vv',0x4042,4),2];
$chunks{$I{ok}}=[base(68,sibling=>[$I{bar}|1,SAME_BLOCK],moniker=>$I{okm},accel=>0x0f1b,hints=>$I{okh},states=>0xc080).pack('vvv',0,0,0),7];
$chunks{$I{okm}}=[moniker('OK',0xfe),2];
$chunks{$I{okh}}=[pack('vv',0x4003,4),2];
{ my $t=$chunks{0x30+4*$#items}[0]; set16(\$t,12,$I{grp}); $chunks{0x30+4*$#items}[0]=$t; }
# ---- size at startup fitted to the content: window hint 0x4041 with 7,2 on
# the primary (as in GeoZeit 1.4); the view keeps its preferred size $w x $h
# and still grows with the window
my $primary_hints=$c; $c+=2;
{ my $p=$chunks{$primary_h}[0]; set16(\$p,0x18,$primary_hints); $chunks{$primary_h}[0]=$p; }
$chunks{$primary_hints}=[pack('v2',0x4041,8).pack('v2',7,2),2];
# ---- the GeoWorks file dialogs (app/fdlg.inc), as in the PDF-Betrachter /
# Font-Installer (there from WORLD\VIEWER.GEO): GenSummons (attributes 0x6A
# ... 0x40), hints 0x4200 / 0x402A / 0x4041; GenGlyph title; GenFileSelector
# (99, 225 bytes, hint 0x401F) with the search flags 0xD018 (folders, DOS
# files), mask *.PCX and the action message 0x0C0D to the process; reply bar
# with the default button (0x0C0D) and "Abbruch" (0xFE = Esc). Both dialogs
# hang in an invisible group (0x0C) after the info group.
my %O; $O{$_}=($c+=2)-2 for qw(grp dlg glyph glyph_m dlg_h fs fs_h bar bar_h open open_m open_h cancel cancel_m);
my %S; $S{$_}=($c+=2)-2 for qw(dlg glyph glyph_m dlg_h fs fs_h name nglyph nglyph_m bar bar_h save save_m save_h cancel cancel_m);
my %want=(OD_DLG=>[$O{dlg},0xb0],OD_FS=>[$O{fs},0xb8],OD_OPEN=>[$O{open},0xc0],SD_DLG=>[$S{dlg},0xca],SD_FS=>[$S{fs},0xd2],
          SD_NAME=>[$S{name},0xd6],SD_SAVE=>[$S{save},0xe0],SD_CANCEL=>[$S{cancel},0xe6]);
for (sort keys %want) { die sprintf("%s is chunk %x: app/fdlg.inc must match\n",$_,$want{$_}[0]) unless $want{$_}[0]==$want{$_}[1]; }
{ my $t=$chunks{$I{grp}}[0]; set16(\$t,12,$O{grp}); $chunks{$I{grp}}[0]=$t; }
$chunks{$O{grp}}=[base(80,sibling=>[$fm|1,SAME_BLOCK],child=>[$O{dlg},SAME_BLOCK]).pack('C',0x0c),3];
my $fsel=sub { my ($sib,$hints)=@_; my $f=base(99,sibling=>[$sib,SAME_BLOCK],hints=>$hints); $f.="\0" x (225-length($f));
  substr($f,0xb6,2)=pack('v',0xd018);              # search flags (as Viewer / Notepad)
  substr($f,0xc8,1)=pack('C',0x31);                 # as in the Viewer
  substr($f,0xc9,6)=pack('vvv',0,0x1000,0x0c0d);    # action: process, 0x0C0D
  substr($f,0xcf,6)="*.PCX\0";                     # file mask
  $f };
$chunks{$O{dlg}}=[base(84,sibling=>[$S{dlg},SAME_BLOCK],child=>[$O{glyph},SAME_BLOCK],hints=>$O{dlg_h}).pack('C12',0x6a,(0)x10,0x40),3];
$chunks{$O{dlg_h}}=[pack('v6',0x4200,4,0x402a,4,0x4041,8).pack('v2',0x38,0x10),2];
$chunks{$O{glyph}}=[base(81,sibling=>[$O{fs},SAME_BLOCK],moniker=>$O{glyph_m}).pack('v',0),3];
$chunks{$O{glyph_m}}=[moniker("Bild zum \x85ffnen w\x8ahlen",0xff),2];
$chunks{$O{fs}}=[$fsel->($O{bar},$O{fs_h}),3];
$chunks{$O{fs_h}}=[pack('vv',0x401f,4),2];
$chunks{$O{bar}}=[base(80,sibling=>[$O{dlg}|1,SAME_BLOCK],child=>[$O{open},SAME_BLOCK],hints=>$O{bar_h}).pack('C',0x82),3];
$chunks{$O{bar_h}}=[pack('vv',0x4042,4),2];
$chunks{$O{open}}=[base(68,sibling=>[$O{cancel},SAME_BLOCK],moniker=>$O{open_m},hints=>$O{open_h}).pack('vvv',0,0x1000,0x0c0d),7];
$chunks{$O{open_m}}=[moniker("\x85ffnen",0),2];
$chunks{$O{open_h}}=[pack('vv',0x4003,4),2];
$chunks{$O{cancel}}=[base(68,sibling=>[$O{bar}|1,SAME_BLOCK],moniker=>$O{cancel_m},accel=>0x0f1b,states=>0xc080).pack('vvv',0,0,0),7];
$chunks{$O{cancel_m}}=[moniker('Abbruch',0xfe),2];
# "Bild speichern unter": selector (the folder), name field (GenText 86 as
# the input field of GeoZeit, at most 8 characters), Speichern / Abbruch
$chunks{$S{dlg}}=[base(84,sibling=>[$O{grp}|1,SAME_BLOCK],child=>[$S{glyph},SAME_BLOCK],hints=>$S{dlg_h}).pack('C12',0x6a,(0)x10,0x40),3];
$chunks{$S{dlg_h}}=[pack('v6',0x4200,4,0x402a,4,0x4041,8).pack('v2',0x38,0x10),2];
$chunks{$S{glyph}}=[base(81,sibling=>[$S{fs},SAME_BLOCK],moniker=>$S{glyph_m}).pack('v',0),3];
$chunks{$S{glyph_m}}=[moniker("Bild speichern unter (Ordner w\x8ahlen, Namen eingeben)",0xff),2];
$chunks{$S{fs}}=[$fsel->($S{nglyph},$S{fs_h}),3];
$chunks{$S{fs_h}}=[pack('vv',0x401f,4),2];
$chunks{$S{nglyph}}=[base(81,sibling=>[$S{name},SAME_BLOCK],moniker=>$S{nglyph_m}).pack('v',0),3];
$chunks{$S{nglyph_m}}=[moniker("Name (bis 8 Zeichen, .PCX wird angeh\x8angt):",0xff),2];
$chunks{$S{name}}=[base(86,sibling=>[$S{bar},SAME_BLOCK]).pack('v10',0,0,0x2000,0,0,0x011a,8,0,0x00d8,1).pack('CC',0x02,0x3e)."\0" x 7,3];
$chunks{$S{bar}}=[base(80,sibling=>[$S{dlg}|1,SAME_BLOCK],child=>[$S{save},SAME_BLOCK],hints=>$S{bar_h}).pack('C',0x82),3];
$chunks{$S{bar_h}}=[pack('vv',0x4042,4),2];
$chunks{$S{save}}=[base(68,sibling=>[$S{cancel},SAME_BLOCK],moniker=>$S{save_m},hints=>$S{save_h}).pack('vvv',0,0x1000,0x0c0d),7];
$chunks{$S{save_m}}=[moniker('Speichern',0),2];
$chunks{$S{save_h}}=[pack('vv',0x4003,4),2];
$chunks{$S{cancel}}=[base(68,sibling=>[$S{bar}|1,SAME_BLOCK],moniker=>$S{cancel_m},accel=>0x0f1b,states=>0xc080).pack('vvv',0,0x1000,0x0c0d),7];
$chunks{$S{cancel_m}}=[moniker('Abbruch',0xfe),2];
my $last=$S{cancel_m};
my $count=($last+2-0x20)/2; $count++ if $count%2;
$res[3]{data}=object_block(3,\%chunks,$count);

# ---- application block with icon moniker list (resource 4) ----
my $app=pack('v14',0x3000,71,0,8,0,0,0,0,0x24,0x1003,0x2a,0,0,0x4000);
$app.="\0" x (198-length($app));
set16(\$app,28,0x28); substr($app,30,4)=$token; substr($app,197,1)=pack('C',0x80);
my @types=([5,0x20c6],[6,0x20c1],[7,0x10c6],[8,0x10c1],[9,0x20e1],[10,0x10e1]);
my $list=pack('vvv',0x1081,0x26,0x4000); $list.=pack('vvv',$_->[1],0x22,0x1000|$_->[0]) for @types;
$res[4]{data}=object_block(4,{0x24=>[$app,3],0x26=>[text_moniker($title),2],0x28=>[pack('v4',0x24,0x1003,0,0),2],0x2a=>[$list,2]},6);
for my $t (@types) {
  my ($n)=@$t; my $b=object_block($n,{0x22=>[slurp("$dir/mon_$n.bin"),2]},2);
  substr($b,4,2)=pack('v',0xc000); push @res,{data=>$b,flags=>0x1c7a,relocations=>[[0x23,0,0]]};
}
# resource 11: object block with the Vis object, run by our process (flags 041Ah)
die "Vis object must be resource 11\n" unless @res==11;
{ my $ob=object_block(11,{0x22=>[$inst,3]},2);
  my $fp=unpack('v',substr($ob,0x20,2)); substr($ob,$fp+1,1)=pack('C',3);   # object_block marks 22h as data
  push @res,{data=>$ob,flags=>0x41a,relocations=>[[0x23,0,0]]}; }
my $new=build_geode(name=>$g->{name},extension=>$g->{extension},long_name=>$title,token=>$token,
  attributes=>$g->{attributes},file_type=>1,release=>$g->{release},protocol=>$g->{protocol},
  kernel_protocol=>$g->{kernel_protocol},udata_size=>4096,   # stack: Vis messages nest deeper
  resources=>\@res,
  imports=>[map {{name=>$_->{name},attributes=>$_->{attributes},protocol=>$_->{protocol}}} @{$g->{imports}}],
  process_class=>[1,0x40],application_object=>[4,0x24],exports=>[[1,VIS_CLASS]]);
open my $f,'>:raw',$out or die; print $f $new->{raw}; close $f;
printf "%s: %d bytes, %d resources, menu items %d\n",$out,length($new->{raw}),scalar @res,scalar @items+scalar @vitems+1;
