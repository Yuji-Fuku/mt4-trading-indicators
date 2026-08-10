//+------------------------------------------------------------------+
//|                                               MomentumSignal.mq4 |
//+------------------------------------------------------------------+
#property copyright "Your Name"
#property link      ""
#property version   "1.00"
#property strict
#property indicator_chart_window
#property indicator_buffers 4

//--- プロパティ設定 (Buy1, Sell1, Buy2, Sell2)
#property indicator_color1 clrBlue
#property indicator_type1 DRAW_ARROW
#property indicator_width1 2

#property indicator_color2 clrRed
#property indicator_type2 DRAW_ARROW
#property indicator_width2 2

#property indicator_color3 clrAqua
#property indicator_type3 DRAW_ARROW
#property indicator_width3 2

#property indicator_color4 clrMagenta
#property indicator_type4 DRAW_ARROW
#property indicator_width4 2

//--- 入力パラメーター
input int    RSI_Period          = 14;
input double RSI_Oversold        = 30.0;
input double RSI_Overbought      = 70.0;
input int    BB_Period            = 20;
input double BB_Deviation         = 2.0;
input int    MACD_Fast            = 12;
input int    MACD_Slow            = 26;
input int    MACD_Signal          = 9;
input int    Divergence_Lookback  = 25;
input int    Pattern_Lookback     = 30;
input bool   EnableLogic1         = true;
input bool   EnableLogic2         = true;
input bool   EnableAlerts         = true;
input bool   EnablePush           = false;
input double ArrowOffset_Pips     = 10.0;

//--- バッファ配列
double Buy1Buffer[];
double Sell1Buffer[];
double Buy2Buffer[];
double Sell2Buffer[];

//--- 内部変数
double pipMultiplier = 1.0;
datetime lastAlertTime = 0;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
  {
   IndicatorShortName("MomentumSignal");
   IndicatorDigits(Digits);

   // Buy1 (ロジック1 買い)
   SetIndexBuffer(0, Buy1Buffer);
   SetIndexStyle(0, DRAW_ARROW);
   SetIndexArrow(0, 233); // 上向き矢印
   SetIndexEmptyValue(0, EMPTY_VALUE);

   // Sell1 (ロジック1 売り)
   SetIndexBuffer(1, Sell1Buffer);
   SetIndexStyle(1, DRAW_ARROW);
   SetIndexArrow(1, 234); // 下向き矢印
   SetIndexEmptyValue(1, EMPTY_VALUE);

   // Buy2 (ロジック2 買い)
   SetIndexBuffer(2, Buy2Buffer);
   SetIndexStyle(2, DRAW_ARROW);
   SetIndexArrow(2, 233);
   SetIndexEmptyValue(2, EMPTY_VALUE);

   // Sell2 (ロジック2 売り)
   SetIndexBuffer(3, Sell2Buffer);
   SetIndexStyle(3, DRAW_ARROW);
   SetIndexArrow(3, 234);
   SetIndexEmptyValue(3, EMPTY_VALUE);

   // 5桁ブローカー対策 (ピップス計算用)
   if(Digits == 3 || Digits == 5)
      pipMultiplier = 10.0;
   else
      pipMultiplier = 1.0;

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| 包み足（陽線）の判定                                              |
//+------------------------------------------------------------------+
bool IsBullishEngulfing(int shift)
  {
   if(shift+1 >= Bars) return false;
   bool currentIsBull = Close[shift] > Open[shift];   // 今の足が陽線
   bool prevIsBear = Close[shift+1] < Open[shift+1];  // 前の足が陰線
   bool engulfs = (Open[shift] <= Close[shift+1]) && (Close[shift] >= Open[shift+1]); // 完全に包み込んでいるか
   bool bigEnough = MathAbs(Close[shift] - Open[shift]) > Point * 2; // 実体が極端に小さくないか
   return (currentIsBull && prevIsBear && engulfs && bigEnough);
  }

//+------------------------------------------------------------------+
//| 包み足（陰線）の判定                                              |
//+------------------------------------------------------------------+
bool IsBearishEngulfing(int shift)
  {
   if(shift+1 >= Bars) return false;
   bool currentIsBear = Close[shift] < Open[shift];   // 今の足が陰線
   bool prevIsBull = Close[shift+1] > Open[shift+1];  // 前の足が陽線
   bool engulfs = (Open[shift] >= Close[shift+1]) && (Close[shift] <= Open[shift+1]);
   bool bigEnough = MathAbs(Close[shift] - Open[shift]) > Point * 2;
   return (currentIsBear && prevIsBull && engulfs && bigEnough);
  }

//+------------------------------------------------------------------+
//| 指定範囲の最安値インデックス取得                                  |
//+------------------------------------------------------------------+
int FindSwingLow(int startShift, int endShift)
  {
   int lowestIdx = startShift;
   double lowest = Low[startShift];
   for(int i = startShift; i <= endShift && i < Bars; i++)
     {
      if(Low[i] < lowest)
        {
         lowest = Low[i];
         lowestIdx = i;
        }
     }
   return lowestIdx;
  }

//+------------------------------------------------------------------+
//| 指定範囲の最高値インデックス取得                                  |
//+------------------------------------------------------------------+
int FindSwingHigh(int startShift, int endShift)
  {
   int highestIdx = startShift;
   double highest = High[startShift];
   for(int i = startShift; i <= endShift && i < Bars; i++)
     {
      if(High[i] > highest)
        {
         highest = High[i];
         highestIdx = i;
        }
     }
   return highestIdx;
  }

//+------------------------------------------------------------------+
//| ダブルボトム検出                                                  |
//+------------------------------------------------------------------+
bool DetectDoubleBottom(int shift)
  {
   int halfLookback = Pattern_Lookback / 2;
   int start1 = shift + 1;
   int end1 = shift + halfLookback;
   int start2 = end1 + 1;
   int end2 = shift + Pattern_Lookback;
   
   if(end2 >= Bars) return false;

   // 前半と後半でそれぞれの最安値を探す
   int idx1 = FindSwingLow(start1, end1);
   int idx2 = FindSwingLow(start2, end2);

   if(idx2 <= idx1) return false;

   // ATRを使って2つの底の価格差を許容する
   double atr = iATR(NULL, 0, 14, shift);
   if(MathAbs(Low[idx1] - Low[idx2]) > atr * 0.5) return false;

   // 2番底(idx1)がボリンジャーバンドの下限より上（内側）にあるか
   double bbLower = iBands(NULL, 0, BB_Period, BB_Deviation, 0, PRICE_CLOSE, MODE_LOWER, idx1);
   if(Low[idx1] < bbLower) return false; 

   // 2つの底の間に、両方より高い山（反発）があるか
   int highBetween = FindSwingHigh(idx1, idx2);
   if(High[highBetween] <= Low[idx1] || High[highBetween] <= Low[idx2]) return false;

   return true;
  }

//+------------------------------------------------------------------+
//| ダブルトップ検出                                                  |
//+------------------------------------------------------------------+
bool DetectDoubleTop(int shift)
  {
   int halfLookback = Pattern_Lookback / 2;
   int start1 = shift + 1;
   int end1 = shift + halfLookback;
   int start2 = end1 + 1;
   int end2 = shift + Pattern_Lookback;
   
   if(end2 >= Bars) return false;

   int idx1 = FindSwingHigh(start1, end1);
   int idx2 = FindSwingHigh(start2, end2);

   if(idx2 <= idx1) return false;

   double atr = iATR(NULL, 0, 14, shift);
   if(MathAbs(High[idx1] - High[idx2]) > atr * 0.5) return false;

   double bbUpper = iBands(NULL, 0, BB_Period, BB_Deviation, 0, PRICE_CLOSE, MODE_UPPER, idx1);
   if(High[idx1] > bbUpper) return false;

   int lowBetween = FindSwingLow(idx1, idx2);
   if(Low[lowBetween] >= High[idx1] || Low[lowBetween] >= High[idx2]) return false;

   return true;
  }

//+------------------------------------------------------------------+
//| 過去一定期間でRSIが売られすぎ（Oversold）になったことがあるか       |
//+------------------------------------------------------------------+
bool RSIWasOversold(int shift, int lookback)
  {
   for(int i = shift; i <= shift + lookback && i < Bars; i++)
     {
      double rsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, i);
      if(rsi <= RSI_Oversold) return true;
     }
   return false;
  }

bool RSIWasOverbought(int shift, int lookback)
  {
   for(int i = shift; i <= shift + lookback && i < Bars; i++)
     {
      double rsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, i);
      if(rsi >= RSI_Overbought) return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
//| 指定範囲のRSI最安値/最高値インデックス取得                        |
//+------------------------------------------------------------------+
int FindRSISwingLow(int startShift, int endShift)
  {
   int lowestIdx = startShift;
   double lowestRsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, startShift);
   for(int i = startShift; i <= endShift && i < Bars; i++)
     {
      double rsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, i);
      if(rsi < lowestRsi)
        {
         lowestRsi = rsi;
         lowestIdx = i;
        }
     }
   return lowestIdx;
  }

int FindRSISwingHigh(int startShift, int endShift)
  {
   int highestIdx = startShift;
   double highestRsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, startShift);
   for(int i = startShift; i <= endShift && i < Bars; i++)
     {
      double rsi = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, i);
      if(rsi > highestRsi)
        {
         highestRsi = rsi;
         highestIdx = i;
        }
     }
   return highestIdx;
  }

//+------------------------------------------------------------------+
//| 強気のダイバージェンス検出                                        |
//+------------------------------------------------------------------+
bool DetectBullishDivergence(int shift)
  {
   int halfLookback = Divergence_Lookback / 2;
   int start1 = shift;
   int end1 = shift + halfLookback;
   int start2 = end1 + 1;
   int end2 = shift + Divergence_Lookback;
   
   if(end2 >= Bars) return false;

   // 価格とRSIの直近の底
   int pIdx1 = FindSwingLow(start1, end1);
   int rIdx1 = FindRSISwingLow(start1, end1);
   
   // 価格とRSIの過去の底
   int pIdx2 = FindSwingLow(start2, end2);
   int rIdx2 = FindRSISwingLow(start2, end2);

   double priceRecent = Low[pIdx1];
   double priceOlder = Low[pIdx2];
   double rsiRecent = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, rIdx1);
   double rsiOlder = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, rIdx2);

   // 価格は安値更新（切り下がり）しているのに、RSIは切り上がっている状態
   if(priceRecent < priceOlder && rsiRecent > rsiOlder) return true;
   return false;
  }

//+------------------------------------------------------------------+
//| 弱気のダイバージェンス検出                                        |
//+------------------------------------------------------------------+
bool DetectBearishDivergence(int shift)
  {
   int halfLookback = Divergence_Lookback / 2;
   int start1 = shift;
   int end1 = shift + halfLookback;
   int start2 = end1 + 1;
   int end2 = shift + Divergence_Lookback;
   
   if(end2 >= Bars) return false;

   int pIdx1 = FindSwingHigh(start1, end1);
   int rIdx1 = FindRSISwingHigh(start1, end1);
   
   int pIdx2 = FindSwingHigh(start2, end2);
   int rIdx2 = FindRSISwingHigh(start2, end2);

   double priceRecent = High[pIdx1];
   double priceOlder = High[pIdx2];
   double rsiRecent = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, rIdx1);
   double rsiOlder = iRSI(NULL, 0, RSI_Period, PRICE_CLOSE, rIdx2);

   // 価格は高値更新しているのに、RSIは切り下がっている状態
   if(priceRecent > priceOlder && rsiRecent < rsiOlder) return true;
   return false;
  }

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   // 計算開始位置の決定
   int limit = rates_total - prev_calculated - 1;
   int maxLookback = MathMax(Pattern_Lookback, Divergence_Lookback) + 5;
   
   if(limit > rates_total - maxLookback) limit = rates_total - maxLookback;
   if(limit < 1) limit = 1;

   // 古い足から最新の足に向けて計算
   for(int i = limit; i >= 1; i--)
     {
      // 毎回のループで初期化（矢印を描画しない場所はEMPTY_VALUEにする）
      Buy1Buffer[i] = EMPTY_VALUE;
      Sell1Buffer[i] = EMPTY_VALUE;
      Buy2Buffer[i] = EMPTY_VALUE;
      Sell2Buffer[i] = EMPTY_VALUE;
      
      bool logic1Buy = false, logic1Sell = false, logic2Buy = false, logic2Sell = false;

      //---------------------------------------------------------
      // ロジック1: RSI + ダブルボトム/トップ + 包み足
      //---------------------------------------------------------
      if(EnableLogic1)
        {
         if(RSIWasOversold(i, Pattern_Lookback) && DetectDoubleBottom(i) && IsBullishEngulfing(i))
           {
            Buy1Buffer[i] = Low[i] - ArrowOffset_Pips * Point * pipMultiplier;
            logic1Buy = true;
           }
         if(RSIWasOverbought(i, Pattern_Lookback) && DetectDoubleTop(i) && IsBearishEngulfing(i))
           {
            Sell1Buffer[i] = High[i] + ArrowOffset_Pips * Point * pipMultiplier;
            logic1Sell = true;
           }
        }

      //---------------------------------------------------------
      // ロジック2: MACDダイバージェンス + クロス + 包み足
      //---------------------------------------------------------
      if(EnableLogic2)
        {
         double macdMain = iMACD(NULL, 0, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE, MODE_MAIN, i);
         double macdSig  = iMACD(NULL, 0, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE, MODE_SIGNAL, i);
         double prevMacdMain = iMACD(NULL, 0, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE, MODE_MAIN, i+1);
         double prevMacdSig  = iMACD(NULL, 0, MACD_Fast, MACD_Slow, MACD_Signal, PRICE_CLOSE, MODE_SIGNAL, i+1);
         
         bool macdGold = (macdMain > macdSig) && (prevMacdMain <= prevMacdSig);
         bool macdDead = (macdMain < macdSig) && (prevMacdMain >= prevMacdSig);
         bool histNeg  = (macdMain - macdSig) < 0;

         if(DetectBullishDivergence(i) && macdGold && IsBullishEngulfing(i))
           {
            // 矢印が重ならないよう少しずらして描画
            Buy2Buffer[i] = Low[i] - ArrowOffset_Pips * Point * pipMultiplier * 1.5;
            logic2Buy = true;
           }
         if(DetectBearishDivergence(i) && macdDead && histNeg && IsBearishEngulfing(i))
           {
            Sell2Buffer[i] = High[i] + ArrowOffset_Pips * Point * pipMultiplier * 1.5;
            logic2Sell = true;
           }
        }

      //---------------------------------------------------------
      // アラート処理 (確定足 i==1 のみ実行)
      //---------------------------------------------------------
      if(i == 1 && EnableAlerts && Time[i] != lastAlertTime)
        {
         string msg = "";
         if(logic1Buy) msg = "Buy Signal (Logic 1)";
         else if(logic1Sell) msg = "Sell Signal (Logic 1)";
         else if(logic2Buy) msg = "Buy Signal (Logic 2)";
         else if(logic2Sell) msg = "Sell Signal (Logic 2)";

         if(msg != "")
           {
            Alert(Symbol() + " " + msg);
            Comment(msg);
            if(EnablePush) SendNotification(Symbol() + " " + msg);
            lastAlertTime = Time[i]; // 同じ足で何度も鳴らないように記録
           }
        }
     }
   
   return(rates_total);
  }
//+------------------------------------------------------------------+
