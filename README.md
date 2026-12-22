# Madrid Apartment Rentals: Predictive Regression Modeling

Predictive modeling project developed for the **Regression Models** course in the *MSc in Statistics for Data Science* at **Universidad Carlos III de Madrid (UC3M)**.

The goal is to predict monthly residential rental prices across 10 districts in Madrid ($n = 2,000$ training listings, $500$ test listings), modeling the response as $\log(\text{rent})$ and evaluating out-of-sample performance via **10-fold cross-validated RMSE**.

---

## 📊 Key Results

| Model | Description | Adj. $R^2$ | 10-Fold CV RMSE |
| :--- | :--- | :---: | :---: |
| **Trivial Benchmark** | Constant prediction (sample mean) | — | 0.6510 |
| **M0 (Baseline)** | Additive linear model with raw predictors | 0.7933 | 0.2990 |
| **M1** | Log-transformed `surface_m2` and `metro_dist_m` | 0.8485 | 0.2563 |
| **M2** | `building_age` discretized into 8 bands | 0.8628 | 0.2443 |
| **M3** | Added `floor:elevator` interaction | 0.8759 | 0.2324 |
| **M4** | Added `log_surface_m2:district` interaction | 0.8863 | 0.2229 |
| **M5** | Added quadratic curvature `I(log_surface_m2^2)` | 0.8984 | 0.2110 |
| **M6** | Added `surface_min` ($30\text{ m}^2$ boundary indicator) | 0.8996 | 0.2100 |
| **M7** | Added `metro_nearby` ($\le 80\text{ m}$ slope-change indicator) | 0.9011 | 0.2086 |
| **Final Model (`m_s1`)** | Pruned non-significant predictors (48 parameters) | **0.9012** | **0.2083** |
| **Final Model + Floor** | Truncated predictions at $\log(400)$ market floor | **0.9012** | **0.1992** |

* The final model reduces the RMSE to **less than a third** of the trivial benchmark (0.1992 vs. 0.651), corresponding to a typical relative prediction error of ~22% on the original euro scale.
* Cross-validation error without truncation (0.2083) is only 3.0% higher than in-sample RMSE (0.2022), confirming **no overfitting**.

---

## 🖼️ Key Visualizations

### 1. Target Distribution & Log Transformation
Monthly rent is strongly right-skewed (skewness = 2.41). Taking $\log(\text{rent})$ restores symmetry (skewness = 0.35) and reveals the sharp €400 market floor.

<p align="center">
  <img src="plots/01_hist_rent.png" width="48%" alt="Distribution of monthly rent" />
  <img src="plots/02_hist_log_rent.png" width="48%" alt="Distribution of log(rent)" />
</p>

### 2. Exploratory Analysis: District & Correlations
Location (`district`) is the single strongest independent driver of rental prices in Madrid, with median rent ranging from €745 in Vallecas to €2,010 in Salamanca ($2.7\times$).

<p align="center">
  <img src="plots/07_box_district.png" width="48%" alt="log(rent) by district" />
  <img src="plots/11_corrplot.png" width="48%" alt="Correlation matrix" />
</p>

### 3. Feature Engineering & Key Interaction (`floor × elevator`)
With an elevator, each extra floor raises rent by ~5.8%; without an elevator, each floor lowers rent by ~3.4%.

<p align="center">
  <img src="plots/12_transform_surface.png" width="48%" alt="Log transformation of surface_m2" />
  <img src="plots/10_interaction_floor_elevator.png" width="48%" alt="Interaction: log(rent) vs floor by elevator" />
</p>

### 4. Residual Diagnostics of the Final Model (`m_s1`)
Residuals are centered around zero with roughly constant variance and near-normal tails. The only systematic departure occurs at the lowest fitted values due to the €400 market floor.

<p align="center">
  <img src="plots/15_diagnostics_best_model.png" width="80%" alt="Residual and influence diagnostics" />
</p>

---

## 🛠️ Methodology & Modeling Highlights

* **Zero Data Leakage Pipeline (`prepro()`):** All imputation statistics (district-level median for `metro_dist_m`, global median for `n_photos`, mean of `log(surface_m2)`, and minimum surface threshold) are computed strictly on the training fold inside each 10-fold CV iteration and applied to the validation/test sets.
* **Feature Engineering:**
  * Log-transformations on `surface_m2` and `metro_dist_m` to linearize concave/convex relationships with $\log(\text{rent})$.
  * Discretization of `building_age` into 8 bands to capture its non-monotone price profile.
  * Domain-specific boundary indicators (`surface_min` for $30\text{ m}^2$ censoring; `metro_nearby` for $\le 80\text{ m}$ slope shifts).
  * Key interactions: `floor:elevator` and `log_surface_m2:district`, plus quadratic curvature `I(log_surface_m2^2)`.
* **Variable Selection & Diagnostics:**
  * Partial F-test jointly dropped 4 redundant/uninformative variables (`n_photos`, `total_rooms`, `listing_days`, `photos_missing`; $F = 0.419$, $p = 0.795$).
  * Bidirectional stepwise selection using both **AIC** and **BIC** converged to the exact same 48-parameter model.
  * Generalized VIF ($GVIF^{1/(2Df)} \le 1.95$) confirmed no harmful multicollinearity.
  * Outlier and leverage diagnostics (12 studentized residuals $\vert{}r_i^*\vert{} > 3$, max Cook's $D = 0.02$) showed coefficients shifted by less than 2 standard errors when refitted, justifying keeping all observations.
* **Market Floor Post-Processing:** Predictions are lower-bounded at $\log(400)$ to match the observed €400 minimum rent in the dataset.

---

## 💡 Main Market Insights

1. **Location is the #1 irreplaceable driver:** `district` has the highest unique $R^2$ contribution (**0.244**), followed by `log_surface_m2` (**0.079**), `log_metro_dist_m` (**0.048**), and `elevator` (**0.034**).
2. **Median rent gap:** Ranges from **€745** in Vallecas to **€2,010** in Salamanca (a $2.7\times$ factor).
3. **Price extremes:** 79% of top-decile rentals ($\ge P_{90}$) are located in Salamanca, Chamberí, Centro, or Retiro, while 68% of bottom-decile rentals ($\le P_{10}$) are in Vallecas, Carabanchel, or Usera.

<p align="center">
  <img src="plots/17_bar_features_cheap_vs_expensive.png" width="60%" alt="Features of cheap vs expensive apartments" />
</p>

---

## 📁 Repository Structure

```text
├── final_rent_regression_model.R   # End-to-end EDA, preprocessing, CV, diagnostics & prediction
├── rent_regression_report.pdf      # Full 16-page technical report
├── train_1.csv                     # Training dataset (2,000 Madrid apartment listings)
├── plots/                          # 17 exported EDA, transformation, diagnostic & insight plots
└── README.md

