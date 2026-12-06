//+------------------------------------------------------------------+
//|          GoldenZone_ICT_Bias_Pro_v3.35.mq5                       |
//|  Multi-TF legs: H4 + H1 + M30 + M15                              |
//|  Shared ICT bias + research log + news filter                    |
//|  + Flat Kijun confluence + OB/FVG + HTF swings                   |
//|  Modes: Quality / Balanced / Aggressive                          |
//|  + Visual Confluence Zones + Force Rescan Button                 |
//+------------------------------------------------------------------+
#property copyright "Golden Zone ICT Bias Pro"
#property version   "3.35"
#property strict
#property description "Multi-TF OTE + Flat Kijun + OB/FVG Confluence"
#property description "Modes: Quality | Balanced | Aggressive"
#property description "Visual Zones + Force Rescan Button"

#include <Trade\Trade.mqh>
CTrade trade;

enum ENUM_NEWS_IMPACT { IMPACT_LOW=1, IMPACT_MEDIUM=2, IMPACT_HIGH=3 };
enum ENUM_ICT_BIAS { BIAS_NONE=0, BIAS_BUY=1, BIAS_SELL=-1 };
enum ENUM_CONFLUENCE_MODE { MODE_QUALITY=0, MODE_BALANCED=1, MODE_AGGRESSIVE=2 };

struct NewsEvent {
   datetime time;
   int impact;
   string title;
   string currency;
};

struct LegInfo {
   double high, low;
   datetime highTime, lowTime;
   bool isBullish;
   bool valid;
   string id;
   ENUM_TIMEFRAMES tf;
   string tfTag;
};

struct ICTBiasState {
   ENUM_ICT_BIAS htfDraw;
   ENUM_ICT_BIAS finalBias;
   int buyScore;
   int sellScore;
   string reasons;
};

struct KijunLevel {
   double price;
   datetime time;
   ENUM_TIMEFRAMES tf;
   int period;
   bool isFlat;
   int flatBars;
   string tag;
   bool valid;
};

struct OrderBlock {
   double top, bottom;
   datetime time;
   bool isBullish;
   bool mitigated;
   ENUM_TIMEFRAMES tf;
   string id;
   bool valid;
};

struct FVGZone {
   double top, bottom;
   datetime time;
   bool isBullish;
   bool filled;
   ENUM_TIMEFRAMES tf;
   string id;
   bool valid;
};

struct ConfluenceZone {
   double mid;
   double top, bottom;
   int score;
   string reasons;
   ENUM_ICT_BIAS preferredBias;
   bool valid;
   string sourceTF;
};

//---------------------- INPUTS -------------------------------------
input group "=== Risk Management ==="
input double   RiskPercent              = 0.0;
input double   MaxLot                   = 0.01;
input int      MagicNumber              = 20261202;
input int      Slippage                 = 30;
input int      MaxOpenPositions         = 2;
input int      MaxTotalPendings         = 8;

input group "=== Multi-TF Range Engines ==="
input bool     UseTF_H4                 = true;
input bool     UseTF_H1                 = true;
input bool     UseTF_M30                = true;
input bool     UseTF_M15                = true;
input ENUM_TIMEFRAMES BiasTimeframe     = PERIOD_D1;
input ENUM_TIMEFRAMES EntryTimeframe    = PERIOD_H1;

input group "=== Leg & OTE ==="
input int      ZigZagDepth              = 12;
input int      ZigZagDeviation          = 5;
input int      ZigZagBackstep           = 3;
input double   MinLegPoints_H4          = 120;
input double   MinLegPoints_H1          = 80;
input double   MinLegPoints_M30         = 50;
input double   MinLegPoints_M15         = 35;
input double   OTE_Start                = 0.618;
input double   OTE_End                  = 0.786;
input bool     UseLegQualityFilter      = true;
input double   MinLegATRMultiple        = 1.1;

input group "=== ICT Bias Engine ==="
input bool     UseDrawOnLiquidity       = true;
input bool     UsePremiumDiscount       = true;
input bool     UseLiquiditySweep        = true;
input bool     UseMarketStructure       = true;
input bool     UseOrderBlockFVG         = true;
input bool     UseCandleExhaustion      = true;
input int      MinScoreToTrade          = 15;

input group "=== Scoring Weights ==="
input int      Weight_HTF_Draw          = 35;
input int      Weight_PremiumDiscount   = 30;
input int      Weight_LiquiditySweep    = 25;
input int      Weight_MarketStructure   = 20;
input int      Weight_OrderBlockFVG     = 20;
input int      Weight_Candle            = 15;

input group "=== Direction ==="
input bool     AllowBuy                 = true;
input bool     AllowSell                = true;

input group "=== Entry Confirmation ==="
input double   MinWickRatio             = 0.55;
input bool     UsePinbar                = true;
input bool     UseEngulfing             = true;

input group "=== SL / TP (Points) ==="
input double   MaxSL_Points             = 1000;
input double   MinSL_Points             = 500;
input double   FixedTP_Points           = 100000;
input double   MaxTP_Points             = 150000;

input group "=== Trailing ==="
input double   TrailStart_Points        = 1250;
input double   TrailDistance_Points     = 400;
input bool     MoveToBE_AtTrail         = true;

input group "=== Pending Control ==="
input int      MinMinutesBetweenPendings = 12;
input int      PendingExpirationHours   = 36;
input bool     PlaceOnlyNearOTE         = false;
input bool     UseMarketFallback        = true;
input int      FallbackBarsInOTE        = 3;
input double   NearOTE_TolerancePts     = 180;

input group "=== RESEARCH LOGGING ==="
input bool     InpWriteCSVLog           = true;
input bool     InpLogToCommonFolder     = false;
input bool     InpLogBlockedSignals     = true;
input int      InpLogThrottleSeconds    = 60;
input bool     InpVerbosePrint          = false;
input bool     InpLogBiasEveryBar       = true;

input group "=== NEWS FILTER ==="
input bool     InpUseNewsFilter         = true;
input int      InpNewsBufferMinutes     = 30;
input ENUM_NEWS_IMPACT InpNewsImpact    = IMPACT_HIGH;
input string   InpNewsFileName          = "ff_calendar.csv";
input bool     InpNewsMarkTrades        = true;
input bool     InpNewsBlockPendings     = true;
input bool     InpNewsBlockBiasAction   = true;
input bool     InpNewsTryOnlineRefresh  = false;
input int      InpNewsCacheMinutes      = 60;
input string   InpNewsKeywords          = "FOMC,CPI,NFP,Nonfarm,Payroll,Interest Rate,PPI,PCE,Fed,Unemployment,GDP,Inflation,Powell,Gold,XAU,DXY,Dollar";

input group "=== Session / Cleanup ==="
input bool     UseSessionFilter         = false;
input int      SessionStartHour         = 7;
input int      SessionEndHour           = 20;
input bool     UseAutoCleanup           = true;
input int      MaxFibObjectsToKeep      = 8;

input group "=== Dashboard ==="
input bool     ShowDashboard            = true;
input int      DashboardX               = 20;
input int      DashboardY               = 30;

//==================== NEW v3.30 / v3.35 FEATURES ====================
input group "=== Confluence Mode ==="
input ENUM_CONFLUENCE_MODE ConfluenceMode = MODE_BALANCED;  // Quality / Balanced / Aggressive
input bool     AllowAloneFactors        = true;
input int      MinConfluenceScore_Q     = 4;
input int      MinConfluenceScore_B     = 2;
input int      MinConfluenceScore_A     = 1;

input group "=== Kijun / Ichimoku Levels ==="
input bool     UseKijunLevels           = true;
input bool     UseStandardIchimoku      = true;
input bool     UseCustomKijuns          = true;
input int      Kijun_Custom1            = 103;
input int      Kijun_Custom2            = 233;
input int      Kijun_Custom3            = 337;
input int      Kijun_Custom4            = 610;
input double   KijunFlatTolerancePts    = 28;
input int      MinFlatBars              = 4;
input double   KijunConfluenceTolPts    = 95;

input group "=== Kijun Timeframes ==="
input bool     UseKJ_M1                 = false;
input bool     UseKJ_M5                 = true;
input bool     UseKJ_M15                = true;
input bool     UseKJ_M30                = true;
input bool     UseKJ_H1                 = true;
input bool     UseKJ_H2                 = true;
input bool     UseKJ_H3                 = true;
input bool     UseKJ_H4                 = true;

input group "=== Order Block & FVG ==="
input bool     UseOrderBlocks           = true;
input bool     UseFVG                   = true;
input int      OB_LookbackBars          = 45;
input double   MinOB_SizePts            = 70;
input double   MinFVG_SizePts           = 30;
input bool     PreferUnmitigatedOnly    = true;
input bool     RequireOB_FVG_Overlap    = false;

input group "=== Higher TF Swing Structure ==="
input bool     UseDailySwing            = true;
input bool     UseMonthlySwing          = true;
input double   HTF_SwingTolPts          = 160;

input group "=== Visual Confluence Zones ==="
input bool     DrawConfluenceZones      = true;
input int      MaxZonesToDraw           = 5;
input bool     DrawZoneLabels           = true;
input color    ZoneBuyColor             = C'0,180,100';
input color    ZoneSellColor            = C'200,60,60';
input color    ZoneNeutralColor         = C'100,100,180';
input int      ZoneOpacity              = 35;          // 0-100

input group "=== Force Rescan Button ==="
input bool     ShowForceRescanButton    = true;
input int      ButtonX                  = 20;
input int      ButtonY                  = 460;
input int      ButtonWidth              = 160;
input int      ButtonHeight             = 28;

//---------------------- GLOBALS ------------------------------------
#define TF_COUNT 4
ENUM_TIMEFRAMES g_tfs[TF_COUNT];
string          g_tfTags[TF_COUNT];
bool            g_tfEnabled[TF_COUNT];
double          g_minLegPts[TF_COUNT];
int             g_zzHandles[TF_COUNT];
datetime        g_lastBarTF[TF_COUNT];
LegInfo         g_legs[TF_COUNT];

datetime lastBarBias=0, lastBarEntry=0;
ENUM_TIMEFRAMES lastChartTF=PERIOD_CURRENT;
datetime lastPendingTime=0;
int g_oteBiasBars=0;

ICTBiasState ict;
string g_logFileName="";
string g_lastBlockCode="";
datetime g_lastBlockLogTime=0;

NewsEvent g_newsEvents[];
int g_newsCount=0;
bool g_newsBlockActive=false;
string g_newsBlockingEvent="";
datetime g_newsBlockingEnd=0;
int g_newsBlockingImpact=0;
string g_newsNextEventTitle="";
datetime g_newsNextEventTime=0;
int g_newsNextEventImpact=0;
datetime g_newsLastOnlineFetch=0;

// --- New globals ---
#define MAX_KIJUN 48
#define MAX_OB    24
#define MAX_FVG   24
#define MAX_ZONE  12

KijunLevel   g_kijuns[MAX_KIJUN];
int          g_kijunCount = 0;

OrderBlock   g_obs[MAX_OB];
int          g_obCount = 0;

FVGZone      g_fvgs[MAX_FVG];
int          g_fvgCount = 0;

ConfluenceZone g_zones[MAX_ZONE];
int          g_zoneCount = 0;

double       g_dailySwingHigh = 0, g_dailySwingLow = 0;
double       g_monthlySwingHigh = 0, g_monthlySwingLow = 0;
datetime     g_lastKijunScan = 0;
datetime     g_lastStructureScan = 0;
bool         g_forceRescan = false;

int GetMinScoreForMode()
{
   if(ConfluenceMode == MODE_QUALITY)   return MinConfluenceScore_Q;
   if(ConfluenceMode == MODE_BALANCED)  return MinConfluenceScore_B;
   return MinConfluenceScore_A;
}

string ModeToString()
{
   if(ConfluenceMode == MODE_QUALITY)   return "QUALITY";
   if(ConfluenceMode == MODE_BALANCED)  return "BALANCED";
   return "AGGRESSIVE";
}

//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(Slippage);
   trade.SetTypeFilling(ORDER_FILLING_IOC);

   g_tfs[0]=PERIOD_H4;  g_tfTags[0]="H4";  g_tfEnabled[0]=UseTF_H4;  g_minLegPts[0]=MinLegPoints_H4;
   g_tfs[1]=PERIOD_H1;  g_tfTags[1]="H1";  g_tfEnabled[1]=UseTF_H1;  g_minLegPts[1]=MinLegPoints_H1;
   g_tfs[2]=PERIOD_M30; g_tfTags[2]="M30"; g_tfEnabled[2]=UseTF_M30; g_minLegPts[2]=MinLegPoints_M30;
   g_tfs[3]=PERIOD_M15; g_tfTags[3]="M15"; g_tfEnabled[3]=UseTF_M15; g_minLegPts[3]=MinLegPoints_M15;

   for(int i=0;i<TF_COUNT;i++)
   {
      g_zzHandles[i]=INVALID_HANDLE;
      g_lastBarTF[i]=0;
      g_legs[i].valid=false;
      if(!g_tfEnabled[i]) continue;
      g_zzHandles[i]=iCustom(_Symbol, g_tfs[i], "Examples\\ZigZag", ZigZagDepth, ZigZagDeviation, ZigZagBackstep);
      if(g_zzHandles[i]==INVALID_HANDLE)
      {
         Print("ZigZag failed for ", g_tfTags[i]);
         return INIT_FAILED;
      }
   }

   ict.htfDraw=BIAS_NONE; ict.finalBias=BIAS_NONE;
   ict.buyScore=0; ict.sellScore=0; ict.reasons="";

   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt);
   g_logFileName=StringFormat("ICT_MultiTF_%04d%02d%02d_%s.csv",dt.year,dt.mon,dt.day,_Symbol);

   LoadNewsFromFile();
   if(InpWriteCSVLog) ResearchLog("INIT","v3.35 "+ModeToString());

   // Create Force Rescan button
   if(ShowForceRescanButton) CreateForceRescanButton();

   EventSetTimer(20);
   Print("ICT Bias Pro v3.35 | Mode=",ModeToString()," | Visual Zones + Force Rescan");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(InpWriteCSVLog) ResearchLog("DEINIT","reason="+IntegerToString(reason));
   for(int i=0;i<TF_COUNT;i++)
      if(g_zzHandles[i]!=INVALID_HANDLE) IndicatorRelease(g_zzHandles[i]);
   EventKillTimer();
   ObjectsDeleteAll(0,"GZ_");
   ObjectsDeleteAll(0,"Dash_");
   ObjectsDeleteAll(0,"KJ_");
   ObjectsDeleteAll(0,"OB_");
   ObjectsDeleteAll(0,"FVG_");
   ObjectsDeleteAll(0,"CZ_");      // confluence zones
   ObjectsDeleteAll(0,"Btn_");     // button
}

//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == "Btn_ForceRescan")
      {
         g_forceRescan = true;
         ObjectSetInteger(0, "Btn_ForceRescan", OBJPROP_STATE, false);
         ChartRedraw();
         Print("[ICT3.35] Force Rescan triggered by user");
         ResearchLog("FORCE_RESCAN", "manual");
      }
   }
}

//+------------------------------------------------------------------+
void OnTick()
{
   ENUM_TIMEFRAMES curTF=(ENUM_TIMEFRAMES)Period();
   if(curTF!=lastChartTF)
   {
      lastChartTF=curTF;
      ObjectsDeleteAll(0,"GZ_");
      ObjectsDeleteAll(0,"Dash_");
      ObjectsDeleteAll(0,"KJ_");
      ObjectsDeleteAll(0,"OB_");
      ObjectsDeleteAll(0,"FVG_");
      ObjectsDeleteAll(0,"CZ_");
      for(int i=0;i<TF_COUNT;i++){ g_legs[i].valid=false; g_lastBarTF[i]=0; }
      if(ShowForceRescanButton) CreateForceRescanButton();
   }

   UpdateNewsBlockState();

   datetime tBias=iTime(_Symbol,BiasTimeframe,0);
   if(tBias!=lastBarBias)
   {
      lastBarBias=tBias;
      UpdateHTF_DrawOnLiquidity();
      UpdateHTF_Swings();
   }

   // Update each enabled range TF on new bar
   for(int i=0;i<TF_COUNT;i++)
   {
      if(!g_tfEnabled[i]) continue;
      datetime t=iTime(_Symbol,g_tfs[i],0);
      if(t==g_lastBarTF[i]) continue;
      g_lastBarTF[i]=t;
      UpdateLeg(i);
      if(g_legs[i].valid)
      {
         DrawOTEZone(i);
         ScanOrderBlocksAndFVGs(g_tfs[i]);
      }
   }

   // Periodic or forced Kijun + Confluence rebuild
   if(g_forceRescan || (TimeCurrent() - g_lastKijunScan > 25))
   {
      g_lastKijunScan = TimeCurrent();
      g_forceRescan = false;
      
      // Reset structure counts for clean rescan
      g_obCount = 0;
      g_fvgCount = 0;
      
      if(UseKijunLevels) ScanAllKijuns();
      
      // Re-scan structure on main TFs
      for(int i=0;i<TF_COUNT;i++)
         if(g_tfEnabled[i]) ScanOrderBlocksAndFVGs(g_tfs[i]);
         
      BuildConfluenceZones();
      
      if(DrawConfluenceZones) DrawTopConfluenceZones();
   }

   datetime tEntry=iTime(_Symbol,EntryTimeframe,0);
   if(tEntry!=lastBarEntry)
   {
      lastBarEntry=tEntry;
      UpdateICTBiasAndManage();
   }

   PlacePendingsFromZones();

   ManageOpenPositions();
   if(ShowDashboard) UpdateDashboard();
}

void OnTimer()
{
   CleanPendings();
   if(InpNewsTryOnlineRefresh && !MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_OPTIMIZATION))
   {
      if(TimeCurrent()-g_newsLastOnlineFetch >= InpNewsCacheMinutes*60)
         TryOnlineNewsRefresh();
   }
}

//+------------------------------------------------------------------+
// Force Rescan Button
void CreateForceRescanButton()
{
   string name = "Btn_ForceRescan";
   ObjectDelete(0, name);
   ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, ButtonX);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, ButtonY);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, ButtonWidth);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, ButtonHeight);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString (0, name, OBJPROP_TEXT, "Force Rescan Zones");
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, C'40,80,140');
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString (0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
}

//+------------------------------------------------------------------+
// Logging
int LogFileFlags()
{
   int flags=FILE_CSV|FILE_READ|FILE_WRITE|FILE_ANSI;
   if(InpLogToCommonFolder) flags|=FILE_COMMON;
   return flags;
}

void ResearchLog(const string code, const string details)
{
   if(InpVerbosePrint || code=="INIT"||code=="PENDING"||code=="FALLBACK_MARKET"||code=="BIAS_ACTION"||code=="ZONE"||code=="FORCE_RESCAN")
      Print("[ICT3.35] ",code," | ",details);
   if(!InpWriteCSVLog || StringLen(g_logFileName)==0) return;
   int f=FileOpen(g_logFileName,LogFileFlags(),';');
   if(f==INVALID_HANDLE) return;
   if(FileSize(f)==0)
      FileWrite(f,"server_time","symbol","code","details","htf_draw","final_bias","buy_score","sell_score","news_block","reasons");
   FileSeek(f,0,SEEK_END);
   string htf=(ict.htfDraw==BIAS_BUY?"BUY":(ict.htfDraw==BIAS_SELL?"SELL":"NONE"));
   string fin=(ict.finalBias==BIAS_BUY?"BUY":(ict.finalBias==BIAS_SELL?"SELL":"NONE"));
   FileWrite(f,TimeToString(TimeCurrent(),TIME_DATE|TIME_SECONDS),_Symbol,code,details,htf,fin,
             IntegerToString(ict.buyScore),IntegerToString(ict.sellScore),(g_newsBlockActive?"1":"0"),ict.reasons);
   FileClose(f);
}

void LogBlock(const string code,const string details)
{
   if(!InpLogBlockedSignals) return;
   datetime now=TimeCurrent();
   if(code==g_lastBlockCode && (now-g_lastBlockLogTime)<InpLogThrottleSeconds) return;
   g_lastBlockCode=code; g_lastBlockLogTime=now;
   ResearchLog(code,details);
}

//+------------------------------------------------------------------+
// News
string GetImpactString(int impact){ if(impact==3)return"HIGH"; if(impact==2)return"MEDIUM"; if(impact==1)return"LOW"; return"UNK"; }

int ParseImpactValue(string impactStr)
{
   StringTrimLeft(impactStr); StringTrimRight(impactStr);
   string up=impactStr; StringToUpper(up);
   int num=(int)StringToInteger(impactStr);
   if(num>=1&&num<=3) return num;
   if(StringFind(up,"HIGH")>=0) return 3;
   if(StringFind(up,"MEDIUM")>=0||StringFind(up,"MED")>=0) return 2;
   if(StringFind(up,"LOW")>=0) return 1;
   return 0;
}

bool NewsTitleMatchesKeywords(const string &title)
{
   if(StringLen(InpNewsKeywords)==0) return true;
   string keywords[]; int n=StringSplit(InpNewsKeywords,',',keywords);
   for(int i=0;i<n;i++)
   {
      string kw=keywords[i]; StringTrimLeft(kw); StringTrimRight(kw);
      if(StringLen(kw)==0) continue;
      if(StringFind(title,kw)>=0) return true;
   }
   return false;
}

bool LoadNewsFromFile()
{
   ArrayResize(g_newsEvents,0); g_newsCount=0;
   g_newsNextEventTitle=""; g_newsNextEventTime=0; g_newsNextEventImpact=0;
   if(!InpUseNewsFilter) return true;
   string fname=InpNewsFileName; if(StringLen(fname)==0) fname="ff_calendar.csv";
   int handle=INVALID_HANDLE;
   if(FileIsExist(fname)) handle=FileOpen(fname,FILE_READ|FILE_ANSI|FILE_CSV,';');
   else if(FileIsExist(fname,FILE_COMMON)) handle=FileOpen(fname,FILE_READ|FILE_ANSI|FILE_CSV|FILE_COMMON,';');
   if(handle==INVALID_HANDLE)
   {
      Print("News CSV not found: ",fname);
      return false;
   }
   int loaded=0;
   while(!FileIsEnding(handle))
   {
      string c1=FileReadString(handle);
      if(FileIsEnding(handle)&&StringLen(c1)==0) break;
      string c2=FileReadString(handle);
      string c3=FileReadString(handle);
      string c4=FileReadString(handle);
      string head=c1; StringToUpper(head);
      if(StringFind(head,"DATE")>=0||StringFind(head,"TIME")>=0) continue;
      if(StringLen(c2)==0 && StringFind(c1,",")>=0)
      {
         string parts[]; int pn=StringSplit(c1,',',parts);
         if(pn>=3){ c1=parts[0]; c2=parts[1]; c3=parts[2]; c4=(pn>=4?parts[3]:""); }
      }
      datetime t=StringToTime(c1);
      int imp=ParseImpactValue(c2);
      string title=c3; StringTrimLeft(title); StringTrimRight(title);
      if(t<=0||imp<=0||StringLen(title)==0) continue;
      if(imp<(int)InpNewsImpact) continue;
      if(!NewsTitleMatchesKeywords(title)) continue;
      ArrayResize(g_newsEvents,loaded+1);
      g_newsEvents[loaded].time=t; g_newsEvents[loaded].impact=imp;
      g_newsEvents[loaded].title=title; g_newsEvents[loaded].currency=c4;
      loaded++;
   }
   FileClose(handle);
   g_newsCount=loaded;
   datetime now=TimeCurrent();
   for(int i=0;i<g_newsCount;i++)
   {
      if(g_newsEvents[i].time>=now-InpNewsBufferMinutes*60)
      {
         if(g_newsNextEventTime==0 || g_newsEvents[i].time<g_newsNextEventTime)
         {
            g_newsNextEventTime=g_newsEvents[i].time;
            g_newsNextEventTitle=g_newsEvents[i].title;
            g_newsNextEventImpact=g_newsEvents[i].impact;
         }
      }
   }
   ResearchLog("NEWS_LOADED","count="+IntegerToString(g_newsCount));
   return (g_newsCount>0);
}

void UpdateNewsBlockState()
{
   g_newsBlockActive=false; g_newsBlockingEvent=""; g_newsBlockingEnd=0; g_newsBlockingImpact=0;
   if(!InpUseNewsFilter||g_newsCount==0) return;
   datetime now=TimeCurrent(); int buf=InpNewsBufferMinutes*60;
   for(int i=0;i<g_newsCount;i++)
   {
      datetime t=g_newsEvents[i].time;
      if(now>=t-buf && now<=t+buf)
      {
         g_newsBlockActive=true; g_newsBlockingEvent=g_newsEvents[i].title;
         g_newsBlockingEnd=t+buf; g_newsBlockingImpact=g_newsEvents[i].impact; break;
      }
   }
}

bool IsNewsBlockActive(){ return (InpUseNewsFilter && g_newsBlockActive); }

void TryOnlineNewsRefresh()
{
   g_newsLastOnlineFetch=TimeCurrent();
   if(LoadNewsFromFile()) ResearchLog("NEWS_REFRESH","reloaded CSV");
}

//+------------------------------------------------------------------+
void UpdateHTF_DrawOnLiquidity()
{
   if(!UseDrawOnLiquidity){ ict.htfDraw=BIAS_NONE; return; }
   MqlRates r[]; ArraySetAsSeries(r,true);
   if(CopyRates(_Symbol,BiasTimeframe,0,30,r)<20){ ict.htfDraw=BIAS_NONE; return; }
   double swingHigh=r[2].high, swingLow=r[2].low;
   for(int i=3;i<20;i++){ if(r[i].high>swingHigh) swingHigh=r[i].high; if(r[i].low<swingLow) swingLow=r[i].low; }
   double price=r[1].close, mid=(swingHigh+swingLow)/2.0, lastMove=r[1].close-r[5].close;
   if(price<mid && lastMove<0) ict.htfDraw=BIAS_BUY;
   else if(price>mid && lastMove>0) ict.htfDraw=BIAS_SELL;
   else if(price<mid) ict.htfDraw=BIAS_BUY;
   else if(price>mid) ict.htfDraw=BIAS_SELL;
   else ict.htfDraw=BIAS_NONE;
}

void UpdateHTF_Swings()
{
   MqlRates d[]; ArraySetAsSeries(d,true);
   if(UseDailySwing && CopyRates(_Symbol,PERIOD_D1,0,40,d)>=20)
   {
      g_dailySwingHigh = d[1].high;
      g_dailySwingLow  = d[1].low;
      for(int i=2;i<25;i++)
      {
         if(d[i].high > g_dailySwingHigh) g_dailySwingHigh = d[i].high;
         if(d[i].low  < g_dailySwingLow)  g_dailySwingLow  = d[i].low;
      }
   }

   MqlRates m[]; ArraySetAsSeries(m,true);
   if(UseMonthlySwing && CopyRates(_Symbol,PERIOD_MN1,0,18,m)>=8)
   {
      g_monthlySwingHigh = m[1].high;
      g_monthlySwingLow  = m[1].low;
      for(int i=2;i<12;i++)
      {
         if(m[i].high > g_monthlySwingHigh) g_monthlySwingHigh = m[i].high;
         if(m[i].low  < g_monthlySwingLow)  g_monthlySwingLow  = m[i].low;
      }
   }
}

//+------------------------------------------------------------------+
void UpdateLeg(int idx)
{
   g_legs[idx].valid=false;
   if(g_zzHandles[idx]==INVALID_HANDLE) return;

   double zz[]; ArraySetAsSeries(zz,true);
   if(CopyBuffer(g_zzHandles[idx],0,0,80,zz)<30) return;

   double swingPrices[]; datetime swingTimes[]; int swingTypes[];
   ArrayResize(swingPrices,0); ArrayResize(swingTimes,0); ArrayResize(swingTypes,0);
   int swingCount=0, zzSize=ArraySize(zz);
   ENUM_TIMEFRAMES tf=g_tfs[idx];

   for(int i=1;i<zzSize && swingCount<12;i++)
   {
      if(zz[i]==0.0) continue;
      double high_i=iHigh(_Symbol,tf,i), low_i=iLow(_Symbol,tf,i);
      if(high_i==0||low_i==0) continue;
      bool isHigh=(zz[i]>=high_i-_Point);
      ArrayResize(swingPrices,swingCount+1);
      ArrayResize(swingTimes,swingCount+1);
      ArrayResize(swingTypes,swingCount+1);
      swingPrices[swingCount]=zz[i];
      swingTimes[swingCount]=iTime(_Symbol,tf,i);
      swingTypes[swingCount]=isHigh?1:-1;
      swingCount++;
   }
   if(swingCount<2) return;

   double h=0,l=0; datetime ht=0,lt=0; bool found=false;
   for(int i=0;i<swingCount-1 && !found;i++)
   {
      for(int j=i+1;j<swingCount;j++)
      {
         if(swingTypes[i]==swingTypes[j]) continue;
         if(MathAbs(swingPrices[i]-swingPrices[j])/_Point < g_minLegPts[idx]) continue;
         if(swingTypes[i]==1){ h=swingPrices[i]; ht=swingTimes[i]; l=swingPrices[j]; lt=swingTimes[j]; }
         else { l=swingPrices[i]; lt=swingTimes[i]; h=swingPrices[j]; ht=swingTimes[j]; }
         found=true; break;
      }
   }
   if(!found) return;

   if(UseLegQualityFilter)
   {
      double legSize=MathAbs(h-l), atrSum=0;
      for(int i=1;i<=14;i++) atrSum += iHigh(_Symbol,tf,i)-iLow(_Symbol,tf,i);
      if(legSize < (atrSum/14.0)*MinLegATRMultiple) return;
   }

   g_legs[idx].high=h; g_legs[idx].low=l;
   g_legs[idx].highTime=ht; g_legs[idx].lowTime=lt;
   g_legs[idx].isBullish=(lt<ht);
   g_legs[idx].valid=true;
   g_legs[idx].tf=tf;
   g_legs[idx].tfTag=g_tfTags[idx];
   g_legs[idx].id=g_tfTags[idx]+"_"+TimeToString(ht,TIME_DATE|TIME_MINUTES);
   if(UseAutoCleanup) CleanupOldFibObjects();
   ResearchLog("LEG", g_tfTags[idx]+" "+(g_legs[idx].isBullish?"UP":"DOWN"));
}

//+------------------------------------------------------------------+
void DrawOTEZone(int idx)
{
   if(!g_legs[idx].valid) return;
   string base="GZ_"+g_legs[idx].id;
   ObjectDelete(0,base); ObjectDelete(0,base+"_Zone");
   ObjectCreate(0,base,OBJ_FIBO,0,g_legs[idx].lowTime,g_legs[idx].low,g_legs[idx].highTime,g_legs[idx].high);
   ObjectSetInteger(0,base,OBJPROP_COLOR,clrDimGray);
   ObjectSetInteger(0,base,OBJPROP_STYLE,STYLE_DOT);
   ObjectSetInteger(0,base,OBJPROP_RAY_RIGHT,true);
   ObjectSetInteger(0,base,OBJPROP_BACK,true);
   ObjectSetInteger(0,base,OBJPROP_SELECTABLE,false);
   ObjectSetDouble(0,base,OBJPROP_LEVELVALUE,0,0.0);
   ObjectSetInteger(0,base,OBJPROP_LEVELCOLOR,0,clrGray);
   ObjectSetDouble(0,base,OBJPROP_LEVELVALUE,1,0.5);
   ObjectSetInteger(0,base,OBJPROP_LEVELCOLOR,1,clrGold);
   ObjectSetDouble(0,base,OBJPROP_LEVELVALUE,2,0.618);
   ObjectSetInteger(0,base,OBJPROP_LEVELCOLOR,2,C'255,140,0');
   ObjectSetInteger(0,base,OBJPROP_LEVELWIDTH,2,2);
   ObjectSetDouble(0,base,OBJPROP_LEVELVALUE,3,0.786);
   ObjectSetInteger(0,base,OBJPROP_LEVELCOLOR,3,C'220,20,60');
   ObjectSetInteger(0,base,OBJPROP_LEVELWIDTH,3,2);
   ObjectSetDouble(0,base,OBJPROP_LEVELVALUE,4,1.0);
   ObjectSetInteger(0,base,OBJPROP_LEVELCOLOR,4,clrSilver);

   double range=g_legs[idx].high-g_legs[idx].low;
   double zTop,zBot;
   if(g_legs[idx].isBullish){ zTop=g_legs[idx].high-range*OTE_Start; zBot=g_legs[idx].high-range*OTE_End; }
   else { zTop=g_legs[idx].low+range*OTE_End; zBot=g_legs[idx].low+range*OTE_Start; }
   if(zBot>zTop){ double t=zTop; zTop=zBot; zBot=t; }

   color zoneClr = (idx==0?C'255,185,15':(idx==1?C'64,164,223':(idx==2?C'180,120,255':C'120,220,160')));
   string zn=base+"_Zone";
   ObjectCreate(0,zn,OBJ_RECTANGLE,0,MathMin(g_legs[idx].highTime,g_legs[idx].lowTime),zTop,
                TimeCurrent()+PeriodSeconds(g_tfs[idx])*50,zBot);
   ObjectSetInteger(0,zn,OBJPROP_COLOR,zoneClr);
   ObjectSetInteger(0,zn,OBJPROP_BGCOLOR,zoneClr);
   ObjectSetInteger(0,zn,OBJPROP_FILL,true);
   ObjectSetInteger(0,zn,OBJPROP_BACK,true);
   ObjectSetInteger(0,zn,OBJPROP_SELECTABLE,false);
}

//+------------------------------------------------------------------+
bool IsNearOTE(int idx)
{
   if(!g_legs[idx].valid) return false;
   double range=g_legs[idx].high-g_legs[idx].low;
   double zTop,zBot;
   if(g_legs[idx].isBullish){ zTop=g_legs[idx].high-range*OTE_Start; zBot=g_legs[idx].high-range*OTE_End; }
   else { zTop=g_legs[idx].low+range*OTE_End; zBot=g_legs[idx].low+range*OTE_Start; }
   if(zBot>zTop){ double t=zTop; zTop=zBot; zBot=t; }
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double tol=NearOTE_TolerancePts*_Point;
   return (bid>=zBot-tol && bid<=zTop+tol);
}

bool IsInDiscount(int idx)
{
   if(!g_legs[idx].valid) return false;
   double eq=(g_legs[idx].high+g_legs[idx].low)/2.0;
   return SymbolInfoDouble(_Symbol,SYMBOL_BID) < eq;
}

bool IsInPremium(int idx)
{
   if(!g_legs[idx].valid) return false;
   double eq=(g_legs[idx].high+g_legs[idx].low)/2.0;
   return SymbolInfoDouble(_Symbol,SYMBOL_BID) > eq;
}

int ScoreLTF_Confirmations(ENUM_ICT_BIAS direction)
{
   int score=0;
   MqlRates r[]; ArraySetAsSeries(r,true);
   if(CopyRates(_Symbol,EntryTimeframe,0,25,r)<15) return 0;

   if(UseLiquiditySweep)
   {
      double swingHigh=r[3].high, swingLow=r[3].low;
      for(int i=4;i<15;i++){ if(r[i].high>swingHigh)swingHigh=r[i].high; if(r[i].low<swingLow)swingLow=r[i].low; }
      double body=MathAbs(r[1].close-r[1].open);
      double lowerWick=MathMin(r[1].open,r[1].close)-r[1].low;
      double upperWick=r[1].high-MathMax(r[1].open,r[1].close);
      bool bullSweep=(r[1].low<swingLow)&&(r[1].close>swingLow)&&(r[1].close>r[1].open)&&(lowerWick>body*0.35);
      bool bearSweep=(r[1].high>swingHigh)&&(r[1].close<swingHigh)&&(r[1].close<r[1].open)&&(upperWick>body*0.35);
      if(direction==BIAS_BUY && bullSweep) score+=Weight_LiquiditySweep;
      if(direction==BIAS_SELL && bearSweep) score+=Weight_LiquiditySweep;
   }
   if(UseMarketStructure)
   {
      double sh=r[4].high, sl=r[4].low;
      for(int i=5;i<18;i++){ if(r[i].high>sh)sh=r[i].high; if(r[i].low<sl)sl=r[i].low; }
      double body=MathAbs(r[1].close-r[1].open); double rng=r[1].high-r[1].low+1e-10;
      bool strong=body>rng*0.55;
      bool bullBreak=(r[1].close>sh)&&(r[2].high<=sh)&&strong;
      bool bearBreak=(r[1].close<sl)&&(r[2].low>=sl)&&strong;
      if(direction==BIAS_BUY && bullBreak) score+=Weight_MarketStructure;
      if(direction==BIAS_SELL && bearBreak) score+=Weight_MarketStructure;
   }
   if(UseOrderBlockFVG)
   {
      bool bullFVG=false, bearFVG=false;
      for(int i=2;i<=7;i++)
      {
         if(r[i+1].high<r[i-1].low && r[1].low>r[i+1].high){ bullFVG=true; break; }
         if(r[i+1].low>r[i-1].high && r[1].high<r[i+1].low){ bearFVG=true; break; }
      }
      if(direction==BIAS_BUY && bullFVG) score+=Weight_OrderBlockFVG;
      if(direction==BIAS_SELL && bearFVG) score+=Weight_OrderBlockFVG;
   }
   if(UseCandleExhaustion)
   {
      double upper=r[1].high-MathMax(r[1].open,r[1].close);
      double lower=MathMin(r[1].open,r[1].close)-r[1].low;
      double rng=r[1].high-r[1].low+1e-10;
      bool bullPin=UsePinbar && lower/rng>=MinWickRatio && r[1].close>r[1].open;
      bool bearPin=UsePinbar && upper/rng>=MinWickRatio && r[1].close<r[1].open;
      bool bullEng=UseEngulfing && r[1].close>r[1].open && r[2].close<r[2].open && r[1].close>r[2].open && r[1].open<r[2].close;
      bool bearEng=UseEngulfing && r[1].close<r[1].open && r[2].close>r[2].open && r[1].close<r[2].open && r[1].open>r[2].close;
      if(direction==BIAS_BUY && (bullPin||bullEng)) score+=Weight_Candle;
      if(direction==BIAS_SELL && (bearPin||bearEng)) score+=Weight_Candle;
   }
   return score;
}

//+------------------------------------------------------------------+
// KIJUN ENGINE
double CalcKijun(ENUM_TIMEFRAMES tf, int period, int shift=0)
{
   double hh = iHigh(_Symbol, tf, iHighest(_Symbol, tf, MODE_HIGH, period, shift));
   double ll = iLow (_Symbol, tf, iLowest (_Symbol, tf, MODE_LOW,  period, shift));
   return (hh + ll) * 0.5;
}

bool IsKijunFlat(ENUM_TIMEFRAMES tf, int period, int &flatBarsOut)
{
   flatBarsOut = 0;
   double tol = KijunFlatTolerancePts * _Point;
   double base = CalcKijun(tf, period, 0);
   int count = 0;
   for(int i=1; i<=MathMax(MinFlatBars+3, 12); i++)
   {
      double k = CalcKijun(tf, period, i);
      if(MathAbs(k - base) <= tol) count++;
      else break;
   }
   flatBarsOut = count;
   return (count >= MinFlatBars);
}

void AddKijun(ENUM_TIMEFRAMES tf, int period, const string tfName)
{
   if(g_kijunCount >= MAX_KIJUN) return;
   double price = CalcKijun(tf, period, 0);
   if(price <= 0) return;

   int flatBars = 0;
   bool flat = IsKijunFlat(tf, period, flatBars);

   // Quality: only truly flat
   if(ConfluenceMode == MODE_QUALITY && !flat) return;
   // Balanced: prefer flat, allow mild
   if(ConfluenceMode == MODE_BALANCED && !flat && flatBars < 2) return;

   g_kijuns[g_kijunCount].price     = NormalizeDouble(price, _Digits);
   g_kijuns[g_kijunCount].time      = iTime(_Symbol, tf, 0);
   g_kijuns[g_kijunCount].tf        = tf;
   g_kijuns[g_kijunCount].period    = period;
   g_kijuns[g_kijunCount].isFlat    = flat;
   g_kijuns[g_kijunCount].flatBars  = flatBars;
   g_kijuns[g_kijunCount].tag       = "KJ_"+tfName+"_"+IntegerToString(period);
   g_kijuns[g_kijunCount].valid     = true;
   g_kijunCount++;
}

void ScanAllKijuns()
{
   g_kijunCount = 0;
   if(!UseKijunLevels) return;

   int stdPeriods[3] = {9, 26, 52};
   int custPeriods[4];
   custPeriods[0]=Kijun_Custom1; custPeriods[1]=Kijun_Custom2;
   custPeriods[2]=Kijun_Custom3; custPeriods[3]=Kijun_Custom4;

   struct TFItem { ENUM_TIMEFRAMES tf; string name; bool enabled; };
   TFItem tfs[8];
   tfs[0].tf=PERIOD_M1;  tfs[0].name="M1";  tfs[0].enabled=UseKJ_M1;
   tfs[1].tf=PERIOD_M5;  tfs[1].name="M5";  tfs[1].enabled=UseKJ_M5;
   tfs[2].tf=PERIOD_M15; tfs[2].name="M15"; tfs[2].enabled=UseKJ_M15;
   tfs[3].tf=PERIOD_M30; tfs[3].name="M30"; tfs[3].enabled=UseKJ_M30;
   tfs[4].tf=PERIOD_H1;  tfs[4].name="H1";  tfs[4].enabled=UseKJ_H1;
   tfs[5].tf=PERIOD_H2;  tfs[5].name="H2";  tfs[5].enabled=UseKJ_H2;
   tfs[6].tf=PERIOD_H3;  tfs[6].name="H3";  tfs[6].enabled=UseKJ_H3;
   tfs[7].tf=PERIOD_H4;  tfs[7].name="H4";  tfs[7].enabled=UseKJ_H4;

   for(int t=0; t<8; t++)
   {
      if(!tfs[t].enabled) continue;
      if(ConfluenceMode != MODE_AGGRESSIVE && (tfs[t].tf==PERIOD_M1 || tfs[t].tf==PERIOD_M5))
         if(!UseKJ_M1 && !UseKJ_M5) continue;

      if(UseStandardIchimoku)
         for(int p=0; p<3; p++) AddKijun(tfs[t].tf, stdPeriods[p], tfs[t].name);

      if(UseCustomKijuns)
         for(int p=0; p<4; p++)
            if(custPeriods[p] > 5) AddKijun(tfs[t].tf, custPeriods[p], tfs[t].name);
   }
}

//+------------------------------------------------------------------+
// ORDER BLOCK + FVG SCANNER (refined)
void ScanOrderBlocksAndFVGs(ENUM_TIMEFRAMES tf)
{
   if(!UseOrderBlocks && !UseFVG) return;

   MqlRates r[]; ArraySetAsSeries(r,true);
   int need = MathMax(OB_LookbackBars, 30);
   if(CopyRates(_Symbol, tf, 0, need, r) < 20) return;

   string tfName = EnumToString(tf);
   StringReplace(tfName, "PERIOD_", "");

   // --- Order Blocks (improved displacement filter) ---
   if(UseOrderBlocks)
   {
      for(int i=3; i<OB_LookbackBars-3 && g_obCount < MAX_OB; i++)
      {
         // Bullish OB
         double bodyPrev = MathAbs(r[i-1].close - r[i-1].open);
         double rangeCurr = r[i].high - r[i].low + 1e-10;
         bool bullDisp = (r[i-1].close > r[i-1].open) && (bodyPrev > rangeCurr * 0.55)
                         && r[i-1].close > r[i+1].high && r[i].close < r[i].open;
         if(bullDisp)
         {
            double size = (r[i].high - r[i].low) / _Point;
            if(size >= MinOB_SizePts)
            {
               bool mitigated = false;
               for(int k=1; k<i; k++) if(r[k].low < r[i].low) { mitigated=true; break; }
               if(PreferUnmitigatedOnly && mitigated) continue;

               g_obs[g_obCount].top      = r[i].high;
               g_obs[g_obCount].bottom   = r[i].low;
               g_obs[g_obCount].time     = r[i].time;
               g_obs[g_obCount].isBullish= true;
               g_obs[g_obCount].mitigated= mitigated;
               g_obs[g_obCount].tf       = tf;
               g_obs[g_obCount].id       = "OB_"+tfName+"_B_"+TimeToString(r[i].time,TIME_DATE|TIME_MINUTES);
               g_obs[g_obCount].valid    = true;
               g_obCount++;
            }
         }

         // Bearish OB
         bool bearDisp = (r[i-1].close < r[i-1].open) && (bodyPrev > rangeCurr * 0.55)
                         && r[i-1].close < r[i+1].low && r[i].close > r[i].open;
         if(bearDisp)
         {
            double size = (r[i].high - r[i].low) / _Point;
            if(size >= MinOB_SizePts)
            {
               bool mitigated = false;
               for(int k=1; k<i; k++) if(r[k].high > r[i].high) { mitigated=true; break; }
               if(PreferUnmitigatedOnly && mitigated) continue;

               g_obs[g_obCount].top      = r[i].high;
               g_obs[g_obCount].bottom   = r[i].low;
               g_obs[g_obCount].time     = r[i].time;
               g_obs[g_obCount].isBullish= false;
               g_obs[g_obCount].mitigated= mitigated;
               g_obs[g_obCount].tf       = tf;
               g_obs[g_obCount].id       = "OB_"+tfName+"_S_"+TimeToString(r[i].time,TIME_DATE|TIME_MINUTES);
               g_obs[g_obCount].valid    = true;
               g_obCount++;
            }
         }
      }
   }

   // --- Fair Value Gaps ---
   if(UseFVG)
   {
      for(int i=2; i<OB_LookbackBars-2 && g_fvgCount < MAX_FVG; i++)
      {
         // Bullish FVG
         if(r[i+1].high < r[i-1].low)
         {
            double gap = r[i-1].low - r[i+1].high;
            if(gap / _Point >= MinFVG_SizePts)
            {
               bool filled = false;
               for(int k=1; k<i; k++) if(r[k].low <= r[i+1].high) { filled=true; break; }
               if(PreferUnmitigatedOnly && filled) continue;

               g_fvgs[g_fvgCount].top     = r[i-1].low;
               g_fvgs[g_fvgCount].bottom  = r[i+1].high;
               g_fvgs[g_fvgCount].time    = r[i].time;
               g_fvgs[g_fvgCount].isBullish = true;
               g_fvgs[g_fvgCount].filled  = filled;
               g_fvgs[g_fvgCount].tf      = tf;
               g_fvgs[g_fvgCount].id      = "FVG_"+tfName+"_B_"+TimeToString(r[i].time,TIME_DATE|TIME_MINUTES);
               g_fvgs[g_fvgCount].valid   = true;
               g_fvgCount++;
            }
         }
         // Bearish FVG
         if(r[i+1].low > r[i-1].high)
         {
            double gap = r[i+1].low - r[i-1].high;
            if(gap / _Point >= MinFVG_SizePts)
            {
               bool filled = false;
               for(int k=1; k<i; k++) if(r[k].high >= r[i+1].low) { filled=true; break; }
               if(PreferUnmitigatedOnly && filled) continue;

               g_fvgs[g_fvgCount].top     = r[i+1].low;
               g_fvgs[g_fvgCount].bottom  = r[i-1].high;
               g_fvgs[g_fvgCount].time    = r[i].time;
               g_fvgs[g_fvgCount].isBullish = false;
               g_fvgs[g_fvgCount].filled  = filled;
               g_fvgs[g_fvgCount].tf      = tf;
               g_fvgs[g_fvgCount].id      = "FVG_"+tfName+"_S_"+TimeToString(r[i].time,TIME_DATE|TIME_MINUTES);
               g_fvgs[g_fvgCount].valid   = true;
               g_fvgCount++;
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
// CONFLUENCE ZONE BUILDER (refined scoring)
void BuildConfluenceZones()
{
   g_zoneCount = 0;
   double tol = KijunConfluenceTolPts * _Point;
   double htfTol = HTF_SwingTolPts * _Point;

   // 1. OTE mids from legs
   for(int i=0; i<TF_COUNT; i++)
   {
      if(!g_tfEnabled[i] || !g_legs[i].valid) continue;
      double range = g_legs[i].high - g_legs[i].low;
      double mid = g_legs[i].isBullish ?
                   g_legs[i].high - range * ((OTE_Start+OTE_End)/2.0) :
                   g_legs[i].low  + range * ((OTE_Start+OTE_End)/2.0);

      int oteScore = 2;
      if(g_tfs[i] >= PERIOD_H1) oteScore += 1;
      if(g_tfs[i] >= PERIOD_H4) oteScore += 1;
      CreateOrUpdateZone(mid, range*0.09, g_tfTags[i], g_legs[i].isBullish ? BIAS_BUY : BIAS_SELL, "OTE_"+g_tfTags[i], oteScore);
   }

   // 2. Kijuns (flat gets higher weight)
   for(int k=0; k<g_kijunCount; k++)
   {
      if(!g_kijuns[k].valid) continue;
      int baseScore = g_kijuns[k].isFlat ? 3 : 1;
      if(g_kijuns[k].flatBars >= 8) baseScore += 1;
      if(g_kijuns[k].tf >= PERIOD_H1) baseScore += 1;
      if(g_kijuns[k].tf >= PERIOD_H4) baseScore += 1;
      // Higher periods get slight bonus
      if(g_kijuns[k].period >= 100) baseScore += 1;
      CreateOrUpdateZone(g_kijuns[k].price, tol*0.55, EnumToString(g_kijuns[k].tf), BIAS_NONE, g_kijuns[k].tag, baseScore);
   }

   // 3. Order Blocks
   for(int o=0; o<g_obCount; o++)
   {
      if(!g_obs[o].valid) continue;
      double mid = (g_obs[o].top + g_obs[o].bottom) * 0.5;
      int sc = g_obs[o].mitigated ? 1 : 3;
      if(g_obs[o].tf >= PERIOD_H1) sc += 1;
      CreateOrUpdateZone(mid, (g_obs[o].top-g_obs[o].bottom)*0.65, EnumToString(g_obs[o].tf),
                         g_obs[o].isBullish ? BIAS_BUY : BIAS_SELL, g_obs[o].id, sc);
   }

   // 4. FVGs
   for(int f=0; f<g_fvgCount; f++)
   {
      if(!g_fvgs[f].valid) continue;
      double mid = (g_fvgs[f].top + g_fvgs[f].bottom) * 0.5;
      int sc = g_fvgs[f].filled ? 1 : 2;
      if(g_fvgs[f].tf >= PERIOD_H1) sc += 1;
      CreateOrUpdateZone(mid, (g_fvgs[f].top-g_fvgs[f].bottom)*0.75, EnumToString(g_fvgs[f].tf),
                         g_fvgs[f].isBullish ? BIAS_BUY : BIAS_SELL, g_fvgs[f].id, sc);
   }

   // 5. HTF Swing boost
   for(int z=0; z<g_zoneCount; z++)
   {
      if(!g_zones[z].valid) continue;
      if(UseDailySwing)
      {
         if(MathAbs(g_zones[z].mid - g_dailySwingHigh) <= htfTol || MathAbs(g_zones[z].mid - g_dailySwingLow) <= htfTol)
         {
            g_zones[z].score += 2;
            g_zones[z].reasons += " +D1Swing";
         }
      }
      if(UseMonthlySwing)
      {
         if(MathAbs(g_zones[z].mid - g_monthlySwingHigh) <= htfTol*1.5 || MathAbs(g_zones[z].mid - g_monthlySwingLow) <= htfTol*1.5)
         {
            g_zones[z].score += 3;
            g_zones[z].reasons += " +MNSwing";
         }
      }
   }

   // Sort by score descending
   for(int i=0; i<g_zoneCount-1; i++)
      for(int j=i+1; j<g_zoneCount; j++)
         if(g_zones[j].score > g_zones[i].score)
         {
            ConfluenceZone tmp = g_zones[i];
            g_zones[i] = g_zones[j];
            g_zones[j] = tmp;
         }
}

void CreateOrUpdateZone(double price, double halfWidth, const string srcTF, ENUM_ICT_BIAS bias, const string reason, int addScore)
{
   for(int z=0; z<g_zoneCount; z++)
   {
      if(!g_zones[z].valid) continue;
      if(MathAbs(g_zones[z].mid - price) <= KijunConfluenceTolPts * _Point)
      {
         g_zones[z].score += addScore;
         g_zones[z].reasons += " +"+reason;
         if(bias != BIAS_NONE && g_zones[z].preferredBias == BIAS_NONE)
            g_zones[z].preferredBias = bias;
         g_zones[z].top    = MathMax(g_zones[z].top, price + halfWidth);
         g_zones[z].bottom = MathMin(g_zones[z].bottom, price - halfWidth);
         g_zones[z].mid    = (g_zones[z].top + g_zones[z].bottom) * 0.5;
         return;
      }
   }

   if(g_zoneCount >= MAX_ZONE) return;
   g_zones[g_zoneCount].mid            = price;
   g_zones[g_zoneCount].top            = price + halfWidth;
   g_zones[g_zoneCount].bottom         = price - halfWidth;
   g_zones[g_zoneCount].score          = addScore;
   g_zones[g_zoneCount].reasons        = reason;
   g_zones[g_zoneCount].preferredBias  = bias;
   g_zones[g_zoneCount].valid          = true;
   g_zones[g_zoneCount].sourceTF       = srcTF;
   g_zoneCount++;
}

//+------------------------------------------------------------------+
// VISUAL DRAWING OF TOP CONFLUENCE ZONES
void DrawTopConfluenceZones()
{
   // Clean previous
   ObjectsDeleteAll(0, "CZ_");

   if(!DrawConfluenceZones || g_zoneCount == 0) return;

   int toDraw = MathMin(MaxZonesToDraw, g_zoneCount);
   datetime t1 = TimeCurrent() - PeriodSeconds(PERIOD_H1)*8;
   datetime t2 = TimeCurrent() + PeriodSeconds(PERIOD_H1)*30;

   for(int z=0; z<toDraw; z++)
   {
      if(!g_zones[z].valid) continue;

      color clr = ZoneNeutralColor;
      if(g_zones[z].preferredBias == BIAS_BUY)  clr = ZoneBuyColor;
      if(g_zones[z].preferredBias == BIAS_SELL) clr = ZoneSellColor;

      string rectName = "CZ_Rect_"+IntegerToString(z);
      ObjectCreate(0, rectName, OBJ_RECTANGLE, 0, t1, g_zones[z].top, t2, g_zones[z].bottom);
      ObjectSetInteger(0, rectName, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, rectName, OBJPROP_BGCOLOR, clr);
      ObjectSetInteger(0, rectName, OBJPROP_FILL, true);
      ObjectSetInteger(0, rectName, OBJPROP_BACK, true);
      ObjectSetInteger(0, rectName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, rectName, OBJPROP_WIDTH, 1);
      // Approximate opacity via style (MT5 has limited alpha on rectangles)
      ObjectSetInteger(0, rectName, OBJPROP_STYLE, STYLE_SOLID);

      if(DrawZoneLabels)
      {
         string lblName = "CZ_Lbl_"+IntegerToString(z);
         string txt = "Z"+IntegerToString(z+1)+" sc="+IntegerToString(g_zones[z].score);
         if(g_zones[z].preferredBias == BIAS_BUY)  txt += " BUY";
         if(g_zones[z].preferredBias == BIAS_SELL) txt += " SELL";
         
         ObjectCreate(0, lblName, OBJ_TEXT, 0, t2, g_zones[z].mid);
         ObjectSetString(0, lblName, OBJPROP_TEXT, txt);
         ObjectSetInteger(0, lblName, OBJPROP_COLOR, clrWhite);
         ObjectSetInteger(0, lblName, OBJPROP_FONTSIZE, 8);
         ObjectSetString(0, lblName, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, lblName, OBJPROP_ANCHOR, ANCHOR_LEFT);
         ObjectSetInteger(0, lblName, OBJPROP_SELECTABLE, false);
      }
   }
   ChartRedraw();
}

//+------------------------------------------------------------------+
void UpdateICTBiasAndManage()
{
   ict.buyScore=0; ict.sellScore=0; ict.reasons=""; ict.finalBias=BIAS_NONE;

   bool anyNear=false, inDisc=false, inPrem=false;
   for(int i=0;i<TF_COUNT;i++)
   {
      if(!g_tfEnabled[i] || !g_legs[i].valid) continue;
      if(IsNearOTE(i)) anyNear=true;
      if(IsInDiscount(i)) inDisc=true;
      if(IsInPremium(i)) inPrem=true;
   }

   if(UseDrawOnLiquidity)
   {
      if(ict.htfDraw==BIAS_BUY){ ict.buyScore+=Weight_HTF_Draw; ict.reasons+="HTF_DrawBUY+ "; }
      else if(ict.htfDraw==BIAS_SELL){ ict.sellScore+=Weight_HTF_Draw; ict.reasons+="HTF_DrawSELL+ "; }
   }
   if(UsePremiumDiscount)
   {
      if(inDisc){ ict.buyScore+=Weight_PremiumDiscount; ict.reasons+="Discount+ "; }
      if(inPrem){ ict.sellScore+=Weight_PremiumDiscount; ict.reasons+="Premium+ "; }
   }

   ict.buyScore += ScoreLTF_Confirmations(BIAS_BUY);
   ict.sellScore+= ScoreLTF_Confirmations(BIAS_SELL);

   if(ict.buyScore>ict.sellScore && ict.buyScore>=MinScoreToTrade && AllowBuy) ict.finalBias=BIAS_BUY;
   else if(ict.sellScore>ict.buyScore && ict.sellScore>=MinScoreToTrade && AllowSell) ict.finalBias=BIAS_SELL;

   if(InpLogBiasEveryBar)
      ResearchLog("BIAS",StringFormat("buy=%d sell=%d final=%s near=%d mode=%s",
                   ict.buyScore,ict.sellScore,
                   (ict.finalBias==BIAS_BUY?"BUY":(ict.finalBias==BIAS_SELL?"SELL":"NONE")), anyNear?1:0, ModeToString()));

   if(anyNear && ict.finalBias!=BIAS_NONE) g_oteBiasBars++;
   else g_oteBiasBars=0;

   if(InpNewsBlockBiasAction && IsNewsBlockActive())
   {
      LogBlock("NEWS_BLOCK_BIAS", g_newsBlockingEvent);
      return;
   }

   // Delete opposite pendings
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket=OrderGetTicket(i);
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=MagicNumber) continue;
      string cmt=OrderGetString(ORDER_COMMENT);
      bool isBuy=(StringFind(cmt,"BUY")>=0);
      bool isSell=(StringFind(cmt,"SELL")>=0);
      if(ict.finalBias==BIAS_BUY && isSell){ trade.OrderDelete(ticket); ResearchLog("BIAS_ACTION","del SELL"); }
      if(ict.finalBias==BIAS_SELL && isBuy){ trade.OrderDelete(ticket); ResearchLog("BIAS_ACTION","del BUY"); }
   }

   // Market fallback
   if(UseMarketFallback && ict.finalBias!=BIAS_NONE && g_oteBiasBars>=FallbackBarsInOTE)
   {
      if(CountMyPositions()==0)
      {
         for(int i=OrdersTotal()-1;i>=0;i--)
         {
            ulong ticket=OrderGetTicket(i);
            if(OrderGetString(ORDER_SYMBOL)==_Symbol && OrderGetInteger(ORDER_MAGIC)==MagicNumber)
               trade.OrderDelete(ticket);
         }
         double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
         double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
         double lot=MaxLot; bool ok=false;
         if(ict.finalBias==BIAS_BUY && AllowBuy)
         {
            double sl=ask-MaxSL_Points*_Point; if(ask-sl<MinSL_Points*_Point) sl=ask-MinSL_Points*_Point;
            double tp=ask+FixedTP_Points*_Point; if(tp-ask>MaxTP_Points*_Point) tp=ask+MaxTP_Points*_Point;
            ok=trade.Buy(lot,_Symbol,ask,NormalizeDouble(sl,_Digits),NormalizeDouble(tp,_Digits),"ICT_BUY_FALLBACK");
         }
         else if(ict.finalBias==BIAS_SELL && AllowSell)
         {
            double sl=bid+MaxSL_Points*_Point; if(sl-bid<MinSL_Points*_Point) sl=bid+MinSL_Points*_Point;
            double tp=bid-FixedTP_Points*_Point; if(bid-tp>MaxTP_Points*_Point) tp=bid-MaxTP_Points*_Point;
            ok=trade.Sell(lot,_Symbol,bid,NormalizeDouble(sl,_Digits),NormalizeDouble(tp,_Digits),"ICT_SELL_FALLBACK");
         }
         if(ok){ ResearchLog("FALLBACK_MARKET",ict.finalBias==BIAS_BUY?"BUY":"SELL"); g_oteBiasBars=0; }
      }
   }
}

//+------------------------------------------------------------------+
void PlacePendingsFromZones()
{
   if(CountMyPendings() >= MaxTotalPendings) return;
   if(CountMyPositions() >= MaxOpenPositions) return;
   if(!IsInTradingSession()) return;
   if(InpNewsBlockPendings && IsNewsBlockActive()) return;
   if(lastPendingTime > 0 && (TimeCurrent()-lastPendingTime) < MinMinutesBetweenPendings*60) return;

   int minScore = GetMinScoreForMode();
   bool placed = false;

   for(int z=0; z<g_zoneCount && !placed; z++)
   {
      if(!g_zones[z].valid) continue;
      if(g_zones[z].score < minScore)
      {
         if(!(AllowAloneFactors && ConfluenceMode != MODE_QUALITY && g_zones[z].score >= 2))
            continue;
      }

      ENUM_ICT_BIAS zoneBias = g_zones[z].preferredBias;
      if(zoneBias == BIAS_NONE) zoneBias = ict.finalBias;
      if(zoneBias == BIAS_NONE) continue;
      if(zoneBias == BIAS_BUY  && !AllowBuy)  continue;
      if(zoneBias == BIAS_SELL && !AllowSell) continue;

      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double dist = MathAbs(bid - g_zones[z].mid) / _Point;
      if(PlaceOnlyNearOTE && dist > NearOTE_TolerancePts * 1.8) continue;

      double mid = NormalizeDouble(g_zones[z].mid, _Digits);
      datetime expiry = TimeCurrent() + PendingExpirationHours * 3600;
      double lot = MaxLot;
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double bidp = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double minDist = MathMax(10, stopsLevel+5) * _Point;
      string tagNews = (InpNewsMarkTrades && IsNewsBlockActive()) ? " [NWS]" : "";
      string comment = "ICT_Z" + IntegerToString(g_zones[z].score) + "_" + (zoneBias==BIAS_BUY?"BUY":"SELL") + tagNews;

      if(HasPendingTag(comment)) continue;

      bool ok = false;
      if(zoneBias == BIAS_BUY)
      {
         double sl = mid - MaxSL_Points*_Point;
         if(mid - sl < MinSL_Points*_Point) sl = mid - MinSL_Points*_Point;
         double tp = mid + FixedTP_Points*_Point;
         if(tp - mid > MaxTP_Points*_Point) tp = mid + MaxTP_Points*_Point;
         sl = NormalizeDouble(sl,_Digits); tp = NormalizeDouble(tp,_Digits);

         if(mid <= ask - minDist) ok = trade.BuyLimit(lot, mid, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiry, comment);
         else if(mid >= ask + minDist) ok = trade.BuyStop(lot, mid, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiry, comment);
      }
      else
      {
         double sl = mid + MaxSL_Points*_Point;
         if(sl - mid < MinSL_Points*_Point) sl = mid + MinSL_Points*_Point;
         double tp = mid - FixedTP_Points*_Point;
         if(mid - tp > MaxTP_Points*_Point) tp = mid - MaxTP_Points*_Point;
         sl = NormalizeDouble(sl,_Digits); tp = NormalizeDouble(tp,_Digits);

         if(mid >= bidp + minDist) ok = trade.SellLimit(lot, mid, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiry, comment);
         else if(mid <= bidp - minDist) ok = trade.SellStop(lot, mid, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiry, comment);
      }

      if(ok)
      {
         ResearchLog("PENDING", comment + " @ " + DoubleToString(mid,_Digits) + " | " + g_zones[z].reasons);
         lastPendingTime = TimeCurrent();
         placed = true;
      }
   }
}

//+------------------------------------------------------------------+
bool IsInTradingSession()
{
   if(!UseSessionFilter) return true;
   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt);
   int hour=dt.hour;
   if(SessionStartHour<SessionEndHour) return (hour>=SessionStartHour && hour<SessionEndHour);
   return (hour>=SessionStartHour || hour<SessionEndHour);
}

int CountMyPendings()
{
   int cnt=0;
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket=OrderGetTicket(i);
      if(OrderGetString(ORDER_SYMBOL)==_Symbol && OrderGetInteger(ORDER_MAGIC)==MagicNumber) cnt++;
   }
   return cnt;
}

int CountMyPositions()
{
   int cnt=0;
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong t=PositionGetTicket(i);
      if(t==0||!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==MagicNumber) cnt++;
   }
   return cnt;
}

bool HasPendingTag(const string tag)
{
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket=OrderGetTicket(i);
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=MagicNumber) continue;
      if(StringFind(OrderGetString(ORDER_COMMENT),tag)>=0) return true;
   }
   return false;
}

void PlacePendingsForTF(int idx) {} // kept for compatibility

//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i=PositionsTotal()-1;i>=0;i--)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket==0||!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=MagicNumber) continue;
      double openPrice=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      double tp=PositionGetDouble(POSITION_TP);
      long type=PositionGetInteger(POSITION_TYPE);
      double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
      double ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK);
      double profitPts=(type==POSITION_TYPE_BUY)?(bid-openPrice)/_Point:(openPrice-ask)/_Point;
      if(profitPts>=TrailStart_Points)
      {
         double newSL;
         if(type==POSITION_TYPE_BUY)
         {
            newSL=bid-TrailDistance_Points*_Point;
            if(MoveToBE_AtTrail && newSL<openPrice) newSL=openPrice+5*_Point;
            newSL=NormalizeDouble(newSL,_Digits);
            if(newSL>sl+5*_Point) trade.PositionModify(ticket,newSL,tp);
         }
         else
         {
            newSL=ask+TrailDistance_Points*_Point;
            if(MoveToBE_AtTrail && newSL>openPrice) newSL=openPrice-5*_Point;
            newSL=NormalizeDouble(newSL,_Digits);
            if(newSL<sl-5*_Point || sl==0) trade.PositionModify(ticket,newSL,tp);
         }
      }
   }
}

void CleanPendings()
{
   for(int i=OrdersTotal()-1;i>=0;i--)
   {
      ulong ticket=OrderGetTicket(i);
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if(OrderGetInteger(ORDER_MAGIC)!=MagicNumber) continue;
      datetime exp=(datetime)OrderGetInteger(ORDER_TIME_EXPIRATION);
      if(exp>0 && TimeCurrent()>exp) trade.OrderDelete(ticket);
   }
}

void CleanupOldFibObjects()
{
   string names[]; datetime times[];
   int total=ObjectsTotal(0,0,-1), count=0;
   for(int i=total-1;i>=0;i--)
   {
      string name=ObjectName(0,i);
      if(StringFind(name,"GZ_")==0 && StringFind(name,"_Zone")<0)
      {
         ArrayResize(names,count+1); ArrayResize(times,count+1);
         names[count]=name; times[count]=(datetime)ObjectGetInteger(0,name,OBJPROP_TIME,0); count++;
      }
   }
   if(count<=MaxFibObjectsToKeep) return;
   for(int i=0;i<count-1;i++)
      for(int j=i+1;j<count;j++)
         if(times[i]>times[j])
         {
            datetime tt=times[i]; times[i]=times[j]; times[j]=tt;
            string nn=names[i]; names[i]=names[j]; names[j]=nn;
         }
   int del=count-MaxFibObjectsToKeep;
   for(int i=0;i<del;i++){ ObjectDelete(0,names[i]); ObjectDelete(0,names[i]+"_Zone"); }
}

//+------------------------------------------------------------------+
void UpdateDashboard()
{
   string p="Dash_"; int x=DashboardX, y=DashboardY;
   ObjectCreate(0,p+"BG",OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,p+"BG",OBJPROP_XDISTANCE,x-10);
   ObjectSetInteger(0,p+"BG",OBJPROP_YDISTANCE,y-10);
   ObjectSetInteger(0,p+"BG",OBJPROP_XSIZE,470);
   ObjectSetInteger(0,p+"BG",OBJPROP_YSIZE,430);
   ObjectSetInteger(0,p+"BG",OBJPROP_BGCOLOR,C'12,12,22');
   ObjectSetInteger(0,p+"BG",OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,p+"BG",OBJPROP_COLOR,clrDimGray);
   ObjectSetInteger(0,p+"BG",OBJPROP_CORNER,CORNER_LEFT_UPPER);

   CreateLabel(p+"Title",x,y,"ICT MULTI-TF v3.35 | "+ModeToString(),clrGold,11);

   string legs="";
   for(int i=0;i<TF_COUNT;i++)
   {
      if(!g_tfEnabled[i]) continue;
      legs += g_tfTags[i]+":"+(g_legs[i].valid?(g_legs[i].isBullish?"UP ":"DN "):"-- ");
   }
   CreateLabel(p+"Legs",x,y+22,"Legs "+legs,clrAqua,9);

   string htf=(ict.htfDraw==BIAS_BUY?"BUY-SIDE LIQ":(ict.htfDraw==BIAS_SELL?"SELL-SIDE LIQ":"NONE"));
   CreateLabel(p+"HTF",x,y+44,"HTF Draw: "+htf,ict.htfDraw!=BIAS_NONE?clrOrange:clrSilver,10);

   CreateLabel(p+"Buy",x,y+68,"BUY score: "+IntegerToString(ict.buyScore),ict.finalBias==BIAS_BUY?clrLime:clrSilver,10);
   CreateLabel(p+"Sell",x,y+90,"SELL score: "+IntegerToString(ict.sellScore),ict.finalBias==BIAS_SELL?clrOrangeRed:clrSilver,10);

   string fin=(ict.finalBias==BIAS_BUY?"→ BUY":(ict.finalBias==BIAS_SELL?"→ SELL":"NEUTRAL"));
   color fc=(ict.finalBias==BIAS_BUY?clrLime:(ict.finalBias==BIAS_SELL?clrOrangeRed:clrSilver));
   CreateLabel(p+"Final",x,y+114,"Final Bias: "+fin,fc,11);

   string zoneInfo = "Zones: "+IntegerToString(g_zoneCount)+" | Kij:"+IntegerToString(g_kijunCount)+
                     " OB:"+IntegerToString(g_obCount)+" FVG:"+IntegerToString(g_fvgCount);
   CreateLabel(p+"Zones",x,y+140,zoneInfo,clrDeepSkyBlue,9);

   string topZone = "Top Zone: none";
   if(g_zoneCount > 0 && g_zones[0].valid)
      topZone = "Top: sc="+IntegerToString(g_zones[0].score)+" "+StringSubstr(g_zones[0].reasons,0,48);
   CreateLabel(p+"TopZ",x,y+162,topZone,clrGold,8);

   string newsTxt="News: OFF";
   if(InpUseNewsFilter)
   {
      if(g_newsCount==0) newsTxt="News: no CSV";
      else if(g_newsBlockActive)
      {
         int minsLeft=(int)MathMax(0,(g_newsBlockingEnd-TimeCurrent())/60);
         newsTxt="News: BLOCK "+IntegerToString(minsLeft)+"m | "+g_newsBlockingEvent;
      }
      else newsTxt="News: CLEAR ("+IntegerToString(g_newsCount)+")";
   }
   CreateLabel(p+"News",x,y+186,newsTxt,g_newsBlockActive?clrTomato:clrSilver,9);

   CreateLabel(p+"Why",x,y+210,"Reasons: "+ict.reasons,clrDarkGray,8);
   CreateLabel(p+"Pend",x,y+234,"Pendings: "+IntegerToString(CountMyPendings())+" / "+IntegerToString(MaxTotalPendings),clrYellow,10);
   CreateLabel(p+"Pos",x,y+256,"Positions: "+IntegerToString(CountMyPositions())+" / "+IntegerToString(MaxOpenPositions),clrYellow,10);
   CreateLabel(p+"TF",x,y+280,"Enabled: H4="+IntegerToString(UseTF_H4)+" H1="+IntegerToString(UseTF_H1)+
               " M30="+IntegerToString(UseTF_M30)+" M15="+IntegerToString(UseTF_M15),clrDodgerBlue,8);
   CreateLabel(p+"Log",x,y+302,"Log: "+(InpWriteCSVLog?g_logFileName:"OFF"),clrDodgerBlue,8);
   CreateLabel(p+"Risk",x,y+324,StringFormat("SL %d-%d | Trail @%.0f | Fallback=%s",
               (int)MinSL_Points,(int)MaxSL_Points,TrailStart_Points,UseMarketFallback?"ON":"OFF"),clrOrange,9);
   CreateLabel(p+"Info",x,y+348,"Kijun+OB+FVG + Visual Zones + Force Rescan",clrDarkGray,8);
   CreateLabel(p+"Zone",x,y+370,"Zones: H4 gold | H1 blue | M30 purple | M15 green",clrDarkGray,8);
   CreateLabel(p+"Btn",x,y+392,"Click 'Force Rescan Zones' button below dashboard",clrSilver,8);
}

void CreateLabel(string name,int x,int y,string text,color clr,int size)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetString(0,name,OBJPROP_FONT,"Consolas");
}
//+------------------------------------------------------------------+
