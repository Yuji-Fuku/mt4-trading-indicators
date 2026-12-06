//+------------------------------------------------------------------+
//|                                     RSI_Div_Breakout_Signal.mq4  |
//+------------------------------------------------------------------+
#property copyright "Your Name"
#property link      ""
#property version   "1.00"
#property strict

// サブウィンドウに表示
#property indicator_separate_window
#property indicator_minimum 0
#property indicator_maximum 100

// 4つのバッファを使用（1mRSI, 5mRSI, 買い矢印, 売り矢印）
#property indicator_buffers 4
#property indicator_color1 clrDodgerBlue
#property indicator_color2 clrRed
#property indicator_color3 clrLime
#property indicator_color4 clrMagenta

#property indicator_width1 2
#property indicator_width2 2
#property indicator_width3 2
#property indicator_width4 2

// 基準線（レベル）の設定
#property indicator_level1 80.0
#property indicator_level2 50.0
#property indicator_level3 20.0
#property indicator_levelcolor clrSilver
#property indicator_levelstyle STYLE_DOT

//--- input parameters (パラメーター)
input int    Inp_RSI_1m_Period = 8;     // 1分足 RSI 期間
input int    Inp_RSI_5m_Period = 14;    // 5分足 RSI 期間
input double Inp_OB_Level = 80.0;       // 買われすぎ水準(ピーク)
input double Inp_OS_Level = 20.0;       // 売られすぎ水準(谷)

//--- indicator buffers
double RSI1mBuffer[];
double RSI5mBuffer[];
double BuySignalBuffer[];
double SellSignalBuffer[];

//--- 状態管理変数（グローバル領域で保持）
int    state_long = 0;
double peak_rsi = 0.0;
double peak_price = 0.0;

int    state_short = 0;
double valley_rsi = 100.0;
double valley_price = 0.0;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- indicator buffers mapping
    SetIndexBuffer(0, RSI1mBuffer);
    SetIndexLabel(0, "RSI(1m)");
    
    SetIndexBuffer(1, RSI5mBuffer);
    SetIndexLabel(1, "RSI(5m)");
    
    SetIndexBuffer(2, BuySignalBuffer);
    SetIndexStyle(2, DRAW_ARROW);
    SetIndexArrow(2, 233); // 上向き矢印
    SetIndexLabel(2, "Buy Signal");
    
    SetIndexBuffer(3, SellSignalBuffer);
    SetIndexStyle(3, DRAW_ARROW);
    SetIndexArrow(3, 234); // 下向き矢印
    SetIndexLabel(3, "Sell Signal");

    return(INIT_SUCCEEDED);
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
    // チャートのバーが不足している場合は処理しない
    if(rates_total < Inp_RSI_5m_Period) return(0);

    // 未計算のバー数を取得
    int limit = rates_total - prev_calculated;

    // 初回ロード時、または履歴が再計算される場合は状態をリセット
    if(prev_calculated == 0) {
        limit = rates_total - 1;
        state_long = 0;
        peak_rsi = 0.0;
        peak_price = 0.0;
        state_short = 0;
        valley_rsi = 100.0;
        valley_price = 0.0;
    } else {
        limit--; // 計算済みの最新足（現在動いている足）から再計算
    }

    // 古いバーから新しいバーへ向かって順番に計算（状態を正しく引き継ぐため）
    for(int i = limit; i >= 0; i--)
    {
        // 1分足チャートに適用することを前提としていますが、念のためPERIOD_M1を指定
        double rsi_1m = iRSI(NULL, PERIOD_M1, Inp_RSI_1m_Period, PRICE_CLOSE, i);
        
        // 5分足のRSIを取得。1分足の時刻(Time[i])が含まれる5分足のバーを正確に特定する
        int shift_5m = iBarShift(NULL, PERIOD_M5, Time[i], false);
        double rsi_5m = iRSI(NULL, PERIOD_M5, Inp_RSI_5m_Period, PRICE_CLOSE, shift_5m);

        // バッファにRSI値を格納
        RSI1mBuffer[i] = rsi_1m;
        RSI5mBuffer[i] = rsi_5m;
        
        // シグナルバッファの初期化
        BuySignalBuffer[i] = EMPTY_VALUE;
        SellSignalBuffer[i] = EMPTY_VALUE;

        // ==========================================
        // 上昇（買い）シグナルの状態管理
        // ==========================================
        if(state_long == 0) {
            if(rsi_1m >= Inp_OB_Level) {
                if(rsi_1m > peak_rsi || peak_rsi == 0.0) {
                    peak_rsi = rsi_1m;
                    peak_price = high[i]; // ヒゲ先を記憶
                }
            } else if(rsi_1m < Inp_OB_Level && peak_rsi >= Inp_OB_Level) {
                state_long = 1; // 80を割ったのでピーク確定、フェーズ1へ
            }
        }
        
        if(state_long == 1) {
            if(rsi_1m < rsi_5m) {
                state_long = 2; // デッドクロスして押し目形成、フェーズ2へ
            } else if(rsi_1m > peak_rsi) {
                // 赤線を下抜ける前に高値を更新してしまった場合はピークを取り直す
                peak_rsi = rsi_1m;
                peak_price = high[i];
            }
        }

        // 買いシグナル点灯条件
        bool is_long_signal = (state_long == 2) && (rsi_1m > rsi_5m) && (rsi_1m > peak_rsi) && (close[i] > peak_price);
        if(is_long_signal) {
            BuySignalBuffer[i] = rsi_1m; // 矢印を青いRSI線の上に描画
            // 状態をリセット
            state_long = 0;
            peak_rsi = 0.0;
            peak_price = 0.0;
        }

        // ==========================================
        // 下落（売り）シグナルの状態管理
        // ==========================================
        if(state_short == 0) {
            if(rsi_1m <= Inp_OS_Level) {
                if(rsi_1m < valley_rsi || valley_rsi == 100.0) {
                    valley_rsi = rsi_1m;
                    valley_price = low[i]; // ヒゲ先を記憶
                }
            } else if(rsi_1m > Inp_OS_Level && valley_rsi <= Inp_OS_Level) {
                state_short = 1; // 20を上回ったので谷確定、フェーズ1へ
            }
        }
        
        if(state_short == 1) {
            if(rsi_1m > rsi_5m) {
                state_short = 2; // ゴールデンクロスして戻り形成、フェーズ2へ
            } else if(rsi_1m < valley_rsi) {
                // 赤線を上抜ける前に安値を更新してしまった場合は谷を取り直す
                valley_rsi = rsi_1m;
                valley_price = low[i];
            }
        }

        // 売りシグナル点灯条件
        bool is_short_signal = (state_short == 2) && (rsi_1m < rsi_5m) && (rsi_1m < valley_rsi) && (close[i] < valley_price);
        if(is_short_signal) {
            SellSignalBuffer[i] = rsi_1m; // 矢印を青いRSI線の上に描画
            // 状態をリセット
            state_short = 0;
            valley_rsi = 100.0;
            valley_price = 0.0;
        }
    }

    return(rates_total);
}
//+------------------------------------------------------------------+
