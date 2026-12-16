# 赤黒（エクストラステージ専用の敵。仮）の専用BGM assets/bgm/bgm_redblack.wav を作るスクリプト。
# 音はすべて計算で作る（録音した音や外部の音は使わない）。ベース曲と同じ 126 BPM・24小節・2,016,000サンプル。
# 使い方: powershell -NoProfile -ExecutionPolicy Bypass -File tools/make_redblack_bgm.ps1
param([string]$OutPath = (Join-Path $PSScriptRoot "..\assets\bgm\bgm_redblack.wav"))
$ErrorActionPreference = "Stop"
$code = @"
using System; using System.IO;
public class RB {
  const int SR=44100, N=2016000, BEAT=21000, S16=5250, BAR=84000;
  static Random rnd=new Random(7);
  // 選んだ試作と1サンプルも違わない音にするため、試作のときに先に使われた乱数の分だけ進めておく
  const int SKIP=2472620; static void Skip(){for(int i=0;i<SKIP;i++)rnd.NextDouble();}
  static double F(double m){return 440.0*Math.Pow(2,(m-69)/12.0);}
  static double[] Buf(){return new double[N];}
  static void Add(double[] b,int at,double[] x,double g){for(int i=0;i<x.Length;i++){b[((at+i)%N+N)%N]+=x[i]*g;}}
  static double Blep(double t,double dt){ if(t<dt){t/=dt;return t+t-t*t-1;} if(t>1-dt){t=(t-1)/dt;return t*t+t+t+1;} return 0;}
  static double Saw(ref double p,double f){double dt=f/SR;p+=dt;if(p>=1)p-=1;return 2*p-1-Blep(p,dt);}
  static double Sq(ref double p,double f){double dt=f/SR;p+=dt;if(p>=1)p-=1;double q=p+0.5;if(q>=1)q-=1;return (p<0.5?1:-1)+Blep(p,dt)-Blep(q,dt);}
  class Svf{double a,b;public double lp,bp,hp;
    public void Run(double v,double fc,double q){fc=Math.Max(20,Math.Min(fc,SR*0.42));double g=Math.Tan(Math.PI*fc/SR),k=1/q,a1=1/(1+g*(g+k)),a2=g*a1,a3=g*a2;double v3=v-b,v1=a1*a+a2*v3,v2=b+a2*a+a3*v3;a=2*v1-a;b=2*v2-b;lp=v2;bp=v1*k;hp=v-k*v1-v2;}}
  static double Fade(int i,int n,int a,int r){double e=1;if(i<a)e=(double)i/a;if(i>n-r)e*=Math.Max(0,(double)(n-i)/r);return e;}
  // ---- drums
  static double[] Kick(double top,double bot,double len,double drive){int n=(int)(len*SR);var o=new double[n];double p=0;for(int i=0;i<n;i++){double t=(double)i/SR;double f=bot+(top-bot)*Math.Exp(-t*32);p+=f/SR;double e=Math.Exp(-t*4.2/len);double c=Math.Exp(-t*500)*0.5*(rnd.NextDouble()*2-1);o[i]=Math.Tanh((Math.Sin(2*Math.PI*p)*e+c)*drive)*Fade(i,n,20,900);}return o;}
  static double[] Snare(double len){int n=(int)(len*SR);var o=new double[n];var f1=new Svf();var f2=new Svf();double p=0;for(int i=0;i<n;i++){double t=(double)i/SR;double w=rnd.NextDouble()*2-1;f1.Run(w,1500,0.8);f2.Run(w,5200,0.7);p+=(175+90*Math.Exp(-t*60))/SR;o[i]=Math.Tanh((f1.bp*1.2+f2.bp*0.55)*Math.Exp(-t*15)*1.5+Math.Sin(2*Math.PI*p)*Math.Exp(-t*20)*0.9)*Fade(i,n,10,600);}return o;}
  static double[] Hat(double dec){int n=(int)(0.25*SR);var o=new double[n];var f=new Svf();for(int i=0;i<n;i++){f.Run(rnd.NextDouble()*2-1,8200,0.8);o[i]=f.hp*Math.Exp(-(double)i/SR*dec)*Fade(i,n,10,400);}return o;}
  static double[] Metal(double f0){int n=(int)(1.6*SR);var o=new double[n];double[] r={1,1.47,2.09,2.56,3.39};for(int i=0;i<n;i++){double t=(double)i/SR,s=0;for(int k=0;k<5;k++)s+=Math.Sin(2*Math.PI*f0*r[k]*t)*Math.Exp(-t*(2.6+k*1.6))/(k+1);o[i]=s*Fade(i,n,60,2000);}return o;}
  // ---- 808: サイン波を歪ませ、小さいスピーカーでも聞こえる倍音を足す
  static double[] Sub808(double m0,double m1,double glideAt,int n,double drive,double dec){var o=new double[n];double p=0;for(int i=0;i<n;i++){double t=(double)i/SR;double x=(double)i/n;double m=x<glideAt?m0:m0+(m1-m0)*Math.Min(1,(x-glideAt)/0.16);double f=F(m)*(1+1.2*Math.Exp(-t*45));p+=f/SR;double e=Math.Exp(-t*dec);double s=Math.Sin(2*Math.PI*p);double d=drive*(0.35+0.65*e);o[i]=(0.62*s+0.38*(Math.Tanh((s+0.22)*d)-Math.Tanh(0.22*d)))*e*Fade(i,n,120,2600);}return o;}
  static double[] Pad(double[] ms,int n,double c0,double c1){var o=new double[n];foreach(double m in ms){double a=rnd.NextDouble(),b=rnd.NextDouble();var f=new Svf();var f2=new Svf();for(int i=0;i<n;i++){double x=(double)i/n;double s=Saw(ref a,F(m)*1.005)+Saw(ref b,F(m)*0.995);double fc=c0+(c1-c0)*Math.Sin(Math.PI*x);f.Run(s,fc,0.9);f2.Run(f.lp,fc,0.7);o[i]+=f2.lp*0.2*Math.Sin(Math.PI*Math.Min(1,x*1.02));}}return o;}
  static double[] Stab(double[] ms){int n=(int)(0.42*SR);var o=new double[n];foreach(double m in ms){double a=rnd.NextDouble(),b=rnd.NextDouble();var f=new Svf();for(int i=0;i<n;i++){double t=(double)i/SR;f.Run(Saw(ref a,F(m)*1.006)+Saw(ref b,F(m)*0.994),250+1900*Math.Exp(-t*14),1.6);o[i]+=f.lp*Math.Exp(-t*9)*0.25*Fade(i,n,40,800);}}return o;}
  static double[] Riser(int n){var o=new double[n];var f=new Svf();for(int i=0;i<n;i++){double x=(double)i/n;f.Run(rnd.NextDouble()*2-1,300*Math.Pow(14,x),1.8);o[i]=f.bp*x*x*Fade(i,n,100,300);}return o;}
  // ---- 響き。ループの継ぎ目で途切れないよう2周まわし、2周目を使う
  static double[] Verb(double[] x,double fb,double damp){int[] d={1557,1867,2203,2647,3079,3541};var y=new double[N];var L=new double[6][];var z=new double[6];var ix=new int[6];for(int k=0;k<6;k++)L[k]=new double[d[k]];for(int pass=0;pass<2;pass++)for(int i=0;i<N;i++){double s=0;for(int k=0;k<6;k++)s+=L[k][ix[k]];double sum=s;for(int k=0;k<6;k++){double v=L[k][ix[k]]-sum/3.0;z[k]+=(v-z[k])*damp;L[k][ix[k]]=x[i]+z[k]*fb;ix[k]=(ix[k]+1)%d[k];}if(pass==1)y[i]=s*0.2;}return y;}
  static double[] Filt(double[] x,double fc,bool hp){var y=new double[N];var f=new Svf();var g=new Svf();for(int pass=0;pass<2;pass++)for(int i=0;i<N;i++){f.Run(x[i],fc,0.707);double v=hp?f.hp:f.lp;g.Run(v,fc,0.707);if(pass==1)y[i]=hp?g.hp:g.lp;}return y;}
  static void Duck(double[] e,int at,double depth,double rel){int n=(int)(rel*SR*4);for(int i=0;i<n;i++){int j=((at+i)%N+N)%N;double v=1-depth*Math.Exp(-(double)i/SR/rel)*Math.Min(1,1.0);if(v<e[j])e[j]=v;}}
  static double[] Ones(){var e=new double[N];for(int i=0;i<N;i++)e[i]=1;return e;}
  static void Smooth(double[] e){double z=1;for(int p=0;p<2;p++)for(int i=0;i<N;i++){z+=(e[i]-z)*0.012;if(p==1)e[i]=z;}}
  static void Write(string path,double[] x,double rmsDb,double body,double air){
    // 小さいスピーカー用: 低音を歪ませて作った倍音（150〜900Hz）と、ドラムの高い所を足す
    var lo=Filt(x,150,false);var h=Buf();for(int i=0;i<N;i++)h[i]=Math.Tanh(lo[i]*2.2+0.25);h=Filt(Filt(h,150,true),900,false);
    var m=Filt(x,150,true);var t=Filt(x,1200,true);for(int i=0;i<N;i++)x[i]=x[i]*0.8+h[i]*body+m[i]*body+t[i]*air;
    x=Filt(x,32,true);double r=0;for(int i=0;i<N;i++)r+=x[i]*x[i];r=Math.Sqrt(r/N);double g=Math.Pow(10,rmsDb/20)/r;
    double pk=0;for(int i=0;i<N;i++){double v=x[i]*g;double a=Math.Abs(v);if(a>0.55)v=Math.Sign(v)*(0.55+0.29*Math.Tanh((a-0.55)/0.29));x[i]=v;pk=Math.Max(pk,Math.Abs(v));}
    using(var w=new BinaryWriter(File.Create(path))){w.Write(new char[]{'R','I','F','F'});w.Write(36+N*2);w.Write("WAVEfmt ".ToCharArray());w.Write(16);w.Write((short)1);w.Write((short)1);w.Write(SR);w.Write(SR*2);w.Write((short)2);w.Write((short)16);w.Write("data".ToCharArray());w.Write(N*2);for(int i=0;i<N;i++)w.Write((short)Math.Round(x[i]*32767));}
    Console.WriteLine(Path.GetFileName(path)+" peak "+(20*Math.Log10(pk)).ToString("F1"));}
  // 2小節ごとの低い音（イ短調。B♭は暗さを出すため）: A A F E | A A B♭ E | A F B♭ E
  static double[] Root={33,33,29,28,33,33,34,28,33,29,34,28};

  // ---- ぶーーん: 少しずつ音程をずらしたノコギリ波4本＋サイン波。下からすべり上がり、こもり→開く→こもる。800Hzより上は出さない
  static double[] Boon(double m,int n,double up,double fall,double c0,double c1,double peakAt,double drive){
    var o=new double[n];double a=0.1,b=0.45,c=0.8,d=0.25,ps=0;var f=new Svf();var f2=new Svf();var f3=new Svf();
    for(int i=0;i<n;i++){double t=(double)i/SR,x=(double)i/n;
      double mm=m-up*Math.Exp(-t*9)-(x>0.78?fall*Math.Pow((x-0.78)/0.22,1.6):0);double fr=F(mm);
      double v=x<peakAt?x/peakAt:1-(x-peakAt)/(1-peakAt);v=v*v*(3-2*v);
      double s=Saw(ref a,fr*1.009)+Saw(ref b,fr*0.991)+0.8*Saw(ref c,fr*2*1.006)+0.8*Saw(ref d,fr*2*0.995);
      double fc=c0*Math.Pow(c1/c0,v);f.Run(s*0.4,fc,1.5);double g=Math.Tanh(f.lp*drive);f2.Run(g,620,0.7);f3.Run(f2.lp,760,0.7);
      ps+=fr/SR;o[i]=(f3.lp*0.62+Math.Sin(2*Math.PI*ps)*0.55)*(0.72+0.28*v)*Fade(i,n,1300,5000);}
    return o;}
  public static void Make(string path){ Skip();
    var low=Buf();var boon=Buf();var dr=Buf();var mu=Buf();var kb=Buf();var e=Ones();var e2=Ones();
    for(int b=0;b<24;b++){double r=Root[b/2];int at=b*BAR;bool intro=b<4,brk=b>=12&&b<16,full=b>=16;
      for(int q=0;q<4;q++){int t=at+q*BEAT;if(!brk||q==0){Add(kb,t,Kick(200,F(r<31?r+12:r)*0.98,0.30,2.4),0.72);Duck(e,t,0.95,0.085);Duck(e2,t,0.6,0.06);}
        if(!brk){Add(dr,t+2*S16,Hat(intro?60:30),intro?0.04:0.075);if(!intro&&q%2==1)Add(dr,t,Snare(0.28),0.2);}
        if(full)for(int s=1;s<4;s++)Add(low,t+s*S16,Sub808(r,r,1,S16+900,2.6,6),0.25);}
      double hi=brk?620:(full?600:(intro?380:480));
      if(b%2==0){Add(boon,at,Boon(r,(int)(BEAT*5.2),7,9,110,hi*1.15,0.18,3.4),1.05);   // 頭で「ぶぅーーん」と鳴って下へ落ちる
        if(!brk){Add(boon,at+6*BEAT,Boon(r,(int)(BEAT*0.9),5,3,110,hi,0.3,3.2),0.8);Add(boon,at+7*BEAT,Boon(r+(full?3:0),(int)(BEAT*0.9),5,3,110,hi,0.3,3.2),0.8);}}
      if(full){int[] st={3,11};foreach(int s in st)Add(mu,at+s*S16,Stab(new double[]{r+24,r+27,r+31,r+36}),0.34);}
      if(b%4==0)Add(mu,at,Pad(new double[]{r+24,r+25,r+31},BAR*4,150,brk?900:420),0.14);
      if(b%4==3)Add(mu,at+12*S16,Metal(F(r+35)),0.11);}
    Add(dr,15*BAR,Riser(4*BEAT),0.3);
    Smooth(e);Smooth(e2);var rum=Filt(Verb(kb,0.88,0.3),120,false);var vs=Verb(Filt(mu,180,true),0.88,0.35);var vd=Verb(Filt(dr,400,true),0.7,0.5);
    var o=Buf();for(int i=0;i<N;i++)o[i]=kb[i]+boon[i]*e2[i]+(low[i]*0.8+Math.Tanh(rum[i]*2)*0.18)*e[i]+dr[i]+mu[i]*(0.35+0.65*e[i])+vs[i]*0.55*(0.4+0.6*e[i])+vd[i]*0.2;Write(path,o,-15.5,1.2,2.0);}
}
"@
Add-Type -TypeDefinition $code
[RB]::Make([IO.Path]::GetFullPath($OutPath))
