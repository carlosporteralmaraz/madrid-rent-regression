# ==============================================================================
# Project Regression Models: predicting apartment rents in Madrid
# ==============================================================================
#
# Carlos Porter Almaraz
#
# ==============================================================================
# Libraries:
library("ggplot2")
library("moments")
library("tidyr")
library("corrplot")
library("car")
library("openxlsx")
# ==============================================================================

rm(list=ls())
# setwd("path/to/project")  # folder with train_1.csv and test_1.csv

#===============================================================================
# 0.- PLOT SETTINGS (folder where all the plots are saved, colors, helpers)
#===============================================================================

# Folder for the plots (created inside the working directory). Change it here:
plot_dir = "plots"
dir.create(plot_dir, showWarnings = FALSE, recursive = TRUE)

# Colors shared by all the plots
col_main  = "#2C7FB8"   # main blue (bars, histograms)
col_pts   = "#6BAED6"   # light blue (points)
col_lm    = "#D7191C"   # red (linear fit)
col_loess = "#08306B"   # dark blue (loess smoother)
col_cheap = "#9ECAE1"   # cheap apartments
col_exp   = "#FC9272"   # expensive apartments
theme_proj = theme_minimal(base_size = 12)

# Shows a ggplot and saves it as png in plot_dir
save_gg = function(p, name, w = 8, h = 5) {
  print(p)
  ggsave(file.path(plot_dir, paste0(name, ".png")), plot = p, width = w, height = h, dpi = 300)
}

# Shows a base-R plot and saves it as png in plot_dir (plot_fun is a function with no arguments)
save_base = function(name, plot_fun, w = 8, h = 6) {
  plot_fun()
  par(mfrow = c(1, 1))
  png(file.path(plot_dir, paste0(name, ".png")), width = w, height = h, units = "in", res = 300)
  plot_fun()
  dev.off()
}

df = read.csv("train_1.csv", stringsAsFactors = TRUE)
df = df[,2:ncol(df)]
X = df[,2:ncol(df)] # X -> used for EDA and plots
X_train = X         # X_train -> raw data, used for CV
y = data.frame(rent=df[,1])

#===============================================================================
# 1 .- EDA
#===============================================================================


# 1.1 .- Number and type of variables

p = ncol(X) # number of variables
n = nrow(X) # number of observations

is_bin = sapply(X, function(x) length(unique(na.omit(x))) == 2)

names_bin = names(X)[is_bin]
names_qual = names(X)[sapply(X, is.factor) & !is_bin]
names_quant_cont = names(X)[sapply(X, is.numeric) & !is_bin]

p_bin  = length(names_bin)
p_qual = length(names_qual)
p_quant = length(names_quant_cont)


# 1.2 .- Missing values (NA)

colSums(is.na(X)) # NAs (n_photos and metro_dist_m)
colSums(X == "")  # Empty cells (energy_cert)
levels(X$energy_cert) = c(levels(X$energy_cert), "Unknown")
X$energy_cert[which(X$energy_cert == "")] = "Unknown"

X$metro_missing = as.numeric(is.na(X$metro_dist_m))
district_metro_median = rep(NA, length(unique(X$district)))
for(i in 1:length(unique(X$district))){
  dis = unique(X$district)[i]
  dis_median = median(X$metro_dist_m[which(X$district==dis)], na.rm = TRUE)
  district_metro_median[i] = dis_median
  X$metro_dist_m[which(X$district==dis & is.na(X$metro_dist_m))] = dis_median
}

X$photos_missing = as.numeric(is.na(X$n_photos))
n_photos_median = median(X$n_photos, na.rm = TRUE)
X$n_photos[which(is.na(X$n_photos))] = n_photos_median


# 1.3 .- Univariate analysis

# Target variable:
summary(y)
p = ggplot(df, aes(x = rent)) +
  geom_histogram(bins = 40, fill = col_main, colour = "white") +
  labs(title = "Distribution of monthly rent",
       x = "Monthly rent (euros)",
       y = "Number of apartments") +
  theme_proj
save_gg(p, "01_hist_rent")
skewness(y)
# Use log(rent) to correct skewness
p = ggplot(df, aes(x = log(rent))) +
  geom_histogram(bins = 40, fill = col_main, colour = "white") +
  labs(title = "Distribution of log(rent)",
       x = "log(monthly rent)",
       y = "Number of apartments") +
  theme_proj
save_gg(p, "02_hist_log_rent")
skewness(log(y)) # -0.5<Skewness<0.5 
y = log(y)
colnames(y) = "log_rent"
Xtot = data.frame(cbind(X,y))
sqrt(var(y))

# Quantitative variables(without binary):
summary(X[,names_quant_cont])
save_base("03_hist_quantitative", function() {
  par(mfrow = c(3, 3))
  for (i in names_quant_cont) {
    hist(X[[i]], col = col_main, border = "white",
         main = paste("Distribution of", i), xlab = i, ylab = "Frequency")
  }
}, w = 10, h = 8)

# Qualitative data:
save_base("04_bar_qualitative", function() {
  par(mfrow = c(1, 2), mar = c(9, 4, 3, 1))
  for (i in names_qual) {
    barplot(table(droplevels(X[[i]])), col = col_main, border = "white", las = 2,
            main = paste("Distribution of", i), ylab = "Number of apartments")
    title(xlab = i, line = 7)
  }
}, w = 12, h = 6)

# Binary data:
save_base("05_bar_binary", function() {
  par(mfrow = c(2, 3))
  for (i in names_bin) {
    barplot(table(X[[i]]), names.arg = c("No", "Yes"), col = c(col_cheap, col_main), border = "white",
            main = paste("Distribution of", i), xlab = "Has the feature?", ylab = "Number of apartments")
  }
}, w = 10, h = 6)


# 1.4 .- Bivariate analysis

# Quantitative data:
yv = y[[1]]
df_long = cbind(log_rent = yv, X[, names_quant_cont]) |>
  pivot_longer(-log_rent, names_to = "variable", values_to = "value")

p = ggplot(df_long, aes(value, log_rent)) +
  geom_point(alpha = 0.25, size = 0.8, colour = col_pts) +
  geom_smooth(method = "lm",    se = FALSE, colour = col_lm,    linewidth = 0.8) +
  geom_smooth(method = "loess", se = FALSE, colour = col_loess, linewidth = 0.8) +
  facet_wrap(~ variable, scales = "free_x", ncol = 4) +
  labs(title = "log(rent) vs quantitative predictors",
       subtitle = "Red: linear fit | Dark blue: loess smoother",
       x = "Value of the predictor",
       y = "log(rent)") +
  theme_proj
save_gg(p, "06_scatter_quantitative", w = 12, h = 8)
# Very linear: bathrooms, listing_days, n_photos, rooms, total_rooms
# Roughly linear: building_age, floor
# Not very linear: metro_dist_m, surface_m2

# Qualitative data:
p = ggplot(X, aes(x = reorder(district, yv, median), y = yv)) +
  geom_boxplot(fill = col_cheap, colour = "grey30", outlier.alpha = 0.3) +
  coord_flip() +
  labs(title = "log(rent) by district", x = "District", y = "log(rent)") +
  theme_proj
save_gg(p, "07_box_district")

p = ggplot(X, aes(x = energy_cert, y = yv, fill = energy_cert)) +
  geom_boxplot(colour = "grey30", outlier.alpha = 0.3, show.legend = FALSE) +
  scale_fill_brewer(palette = "RdYlGn", direction = -1) +
  labs(title = "log(rent) by energy certificate", x = "Energy certificate", y = "log(rent)") +
  theme_proj
save_gg(p, "08_box_energy_cert")

# Binary data:
df_bin = cbind(log_rent = yv, as.data.frame(lapply(X[, names_bin], as.factor)))
df_bin_long = df_bin |>
  pivot_longer(-log_rent, names_to = "variable", values_to = "value")

p = ggplot(df_bin_long, aes(x = value, y = log_rent, fill = value)) +
  geom_boxplot(show.legend = FALSE, colour = "grey30", outlier.alpha = 0.25) +
  scale_fill_manual(values = c("0" = col_cheap, "1" = col_main)) +
  facet_wrap(~ variable, scales = "free_x", ncol = 3) +
  labs(title = "log(rent) by binary variables",
       x = "0 = No, 1 = Yes",
       y = "log(rent)") +
  theme_proj
save_gg(p, "09_box_binary", w = 9, h = 6)

# Effect of the floor depending on whether there is an elevator:
p = ggplot(X, aes(x = floor, y = yv, color = as.factor(elevator))) +
  geom_point(alpha = 0.3, size = 1) +
  geom_smooth(method = "lm", se = FALSE, linewidth = 1) +
  scale_color_manual(values = c("0" = col_lm, "1" = col_main), labels = c("No", "Yes")) +
  labs(title = "Interaction: log(rent) vs floor by elevator",
       x = "Floor",
       y = "log(rent)",
       color = "Elevator") +
  theme_proj
save_gg(p, "10_interaction_floor_elevator")

# Correlations matrix visualization
cor_mat = round(cor(cbind(log_rent = yv, X[, names_quant_cont])), 2)
save_base("11_corrplot", function() {
  corrplot(cor_mat, method = "color", type = "upper", addCoef.col = "black", number.cex = 0.7,
           col = colorRampPalette(c("#B2182B", "white", "#2166AC"))(200),
           tl.col = "black", tl.cex = 0.8,
           title = "Correlation matrix: log(rent) and quantitative predictors",
           mar = c(0, 0, 2, 0))
}, w = 9, h = 8)


#===============================================================================
# 2.- PREPROCESSING
#===============================================================================

# 2.1.- Correct variables which are non-linear with log(rent)
# (these changes on X are to explore them; the model uses prepro(), see 2.2)

# Original vs log scale of a predictor against log(rent)
plot_transform = function(x, var_name, file_name) {
  d = data.frame(log_rent = yv, original = x, transformed = log(x)) |>
    pivot_longer(-log_rent, names_to = "version", values_to = "value")
  d$version = factor(d$version, levels = c("original", "transformed"),
                     labels = c(paste0(var_name, " (original)"),
                                paste0("log(", var_name, ") (transformed)")))
  p = ggplot(d, aes(x = value, y = log_rent)) +
    geom_point(alpha = 0.25, size = 0.8, colour = col_pts) +
    geom_smooth(method = "lm",    se = FALSE, colour = col_lm,    linewidth = 0.8) +
    geom_smooth(method = "loess", se = FALSE, colour = col_loess, linewidth = 0.8) +
    facet_wrap(~ version, scales = "free_x", ncol = 2) +
    labs(title = paste("Effect of the log transformation on", var_name),
         subtitle = "Red: linear fit | Dark blue: loess smoother",
         x = "Value of the predictor",
         y = "log(rent)") +
    theme_proj
  save_gg(p, file_name, w = 10, h = 5)
}

# surface_m2
plot_transform(X$surface_m2, "surface_m2", "12_transform_surface")

# metro_dist_m
plot_transform(X$metro_dist_m, "metro_dist_m", "13_transform_metro")

# building_age
plot_transform(X$building_age, "building_age", "14_transform_age")

# The logarithm clearly fixes surface_m2 and metro_dist_m, so I transform them
X$surface_m2 = log(X$surface_m2)
names(X)[names(X)=="surface_m2"] = "log_surface_m2"
X$metro_dist_m = log(X$metro_dist_m)
names(X)[names(X)=="metro_dist_m"] = "log_metro_dist_m"

# With building_age the logarithm does not help,
# so I turn it into a factor with age bands:
cuts = c(-Inf, 10, 20, 30, 40, 50, 65, 80, Inf)
X$building_age = as.factor(cut(X$building_age, breaks = cuts))


# 2.2 .- Preprocessing function (every statistic is computed on train_data only)

prepro = function(train_data, X_obj) {
  
  # A. Save NAs positions before imputing
  X_obj$metro_missing  = ifelse(is.na(X_obj$metro_dist_m), 1, 0)
  X_obj$photos_missing = ifelse(is.na(X_obj$n_photos), 1, 0)
  
  # B. energy_cert missing values to "Unknown"
  levels(X_obj$energy_cert) = unique(c(levels(X_obj$energy_cert), "Unknown"))
  X_obj$energy_cert[X_obj$energy_cert == "" | is.na(X_obj$energy_cert)] = "Unknown"
  
  # C. Impute metro_dist (district median) and n_photos (global median) with ONLY the train data
  med_metro = tapply(train_data$metro_dist_m, train_data$district, median, na.rm = TRUE)
  na_metro  = is.na(X_obj$metro_dist_m)
  X_obj$metro_dist_m[na_metro] = med_metro[as.character(X_obj$district[na_metro])]
  
  med_photos = median(train_data$n_photos, na.rm = TRUE)
  X_obj$n_photos[is.na(X_obj$n_photos)] = med_photos
  
  # D. Binary to factor
  cols_bin = c("elevator", "parking", "terrace", "furnished", "ac")
  X_obj[, cols_bin] = lapply(X_obj[, cols_bin], as.factor)
  
  # E. Variable transforms: centred log surface, log distance, indicators for the
  #    minimum surface and for being within 80 m of the metro, and age bands
  #    (building_age_num keeps the numeric age to compare models)
  X_obj$log_surface_m2    = log(X_obj$surface_m2)- mean(log(train_data$surface_m2))
  X_obj$log_metro_dist_m  = log(X_obj$metro_dist_m)
  X_obj$surface_min = as.numeric(X_obj$surface_m2 <= min(train_data$surface_m2))
  X_obj$building_age_num = X_obj$building_age
  X_obj$metro_nearby = ifelse(X_obj$log_metro_dist_m <= log(80), 1, 0)  
  cuts = c(-Inf, 10, 20, 30, 40, 50, 65, 80, Inf)
  X_obj$building_age = as.factor(cut(X_obj$building_age, breaks = cuts))
  
  return(X_obj)
}


#===============================================================================
# 3.- MODEL
#===============================================================================

# 3.1 .- CV using prepro function to avoid data leakage

df_model = cbind(log_rent = yv, prepro(train_data = X_train, X_obj = X_train))
df_raw = cbind(log_rent = yv, X_train)

# 10-fold CV to measure the out-of-sample RMSE of log(rent) (official metric)
# trunc = TRUE applies the lower bound of 400 euros to the predictions
cv_rmse = function(formula, data, k = 10, seed = 123, trunc = FALSE) {
  set.seed(seed)
  folds = sample(rep(1:k, length.out = nrow(data)))
  mse_folds = numeric(k)
  for (i in 1:k) {
    train = data[folds!=i,]
    val = data[folds == i,]
    
    train_clean = prepro(train_data = train, X_obj = train)
    val_clean = prepro(train_data = train, X_obj = val)
    
    fit  = lm(formula, data = train_clean)
    pred = predict(fit, newdata = val_clean)
    if (trunc) pred = pmax(pred, log(400))
    mse_folds[i] = mean((val_clean$log_rent - pred)^2)
  }
  sqrt(mean(mse_folds))
}

# 3.2 .- Models comparison

# RMSE and adjusted R2 to see the effectiveness of the interactions/transformations:
M = list(
  M0 = log_rent ~ . - log_surface_m2 - log_metro_dist_m - building_age - surface_min - metro_nearby, # Baseline model, raw variables
  M1 = log_rent ~ . - surface_m2 - metro_dist_m - building_age - surface_min - metro_nearby, # Adding log to surface and metro_dist
  M2 = log_rent ~ . - surface_m2 - metro_dist_m - building_age_num - surface_min - metro_nearby, # Adding building_age as factor
  M3 = log_rent ~ . - surface_m2 - metro_dist_m - building_age_num - surface_min + floor:elevator - metro_nearby, # Interaction floor*elevator
  M4 = log_rent ~ . - surface_m2 - metro_dist_m - building_age_num - surface_min + floor:elevator + log_surface_m2:district - metro_nearby, # Interaction surface*district
  M5 = log_rent ~ . - surface_m2 - metro_dist_m - building_age_num - surface_min + floor:elevator + log_surface_m2:district + I(log_surface_m2^2) - metro_nearby, # log_surface_m2^2 (to capture the curve)
  M6 = log_rent ~ . - surface_m2 - metro_dist_m - building_age_num + floor:elevator + log_surface_m2:district + I(log_surface_m2^2) - metro_nearby, # Adding surface_min (minimum surface)
  M7 = log_rent ~ . - surface_m2 - metro_dist_m - building_age_num + floor:elevator + log_surface_m2:district + I(log_surface_m2^2)  # Adding metro_nearby
  )
data.frame(modelo = names(M),
           R2_adj   = sapply(M, function(f) summary(lm(f, data = df_model))$adj.r.squared),
           RMSE_CV = sapply(M, function(f) cv_rmse(f, df_raw)))

best_model_formula = M$M7
best_model = lm(best_model_formula, data = df_model)
summary(best_model)
# Candidates to be removed because of their p-value: n_photos, total_rooms, listing_days, photos_missing


# 3.3 .- ANOVA: partial F-test

m_s1 = update(best_model, . ~ . - n_photos - total_rooms - listing_days - photos_missing)  # Model without the candidates

anova(m_s1, best_model) # F-test for nested models: with and without the 4 variables
                        # The p-value is large (> 0.05), so we can remove the 4 at once
sapply(list(M7 = formula(best_model), s1 = formula(m_s1)),
       function(f) mean(sapply(1:5, function(s) cv_rmse(f, df_raw, seed = s))))
# Besides, the CV RMSE barely changes (about 0.0003), so it is worth simplifying the model.
best_model = lm(formula(m_s1), data = df_model)
summary(best_model) 


# 3.4.- Stepwise variable selection (both directions, AIC and BIC):

mod_aic = step(best_model, direction = "both", trace = 0)
mod_bic = step(best_model, direction = "both", trace = 0, k = log(nrow(df_model)))

formula(mod_aic)
formula(mod_bic)

sapply(list(s1 = formula(best_model), AIC = formula(mod_aic), BIC = formula(mod_bic)),
       function(f) mean(sapply(1:5, function(s) cv_rmse(f, df_raw, seed = s))))

comparativa = data.frame(
  Modelo       = c("Completo (mod_full)", "Stepwise AIC (mod_aic)", "Stepwise BIC (mod_bic)"),
  Parametros   = c(length(coef(best_model)), length(coef(mod_aic)), length(coef(mod_bic))),
  R2_ajustado  = c(summary(best_model)$adj.r.squared, summary(mod_aic)$adj.r.squared, summary(mod_bic)$adj.r.squared),
  AIC          = c(AIC(best_model), AIC(mod_aic), AIC(mod_bic)),
  BIC          = c(BIC(best_model), BIC(mod_aic), BIC(mod_bic)),
  RMSE_CV_10f  = c(
    cv_rmse(formula(best_model), df_raw),
    cv_rmse(formula(mod_aic),  df_raw),
    cv_rmse(formula(mod_bic),  df_raw)
  )
)
print(comparativa)
# Good result: stepwise with AIC and BIC gives the model we already had, no variable is removed
vif(best_model)


# 3.5 .- VIF to see if Ridge makes sense:

m_main = update(best_model, . ~ . - floor:elevator - district:log_surface_m2 - I(log_surface_m2^2)) # Remove quadratic term and interactions, which are collinear by construction
v = vif(m_main)
print(v)  # Good sign: no multicollinearity


# 3.6 .- Residuals and the rest of the analysis:

# Plots of the assumptions of the model: linearity, normality, constant variance and leverage
save_base("15_diagnostics_best_model", function() {
  par(mfrow = c(2, 2))
  plot(best_model, col = adjustcolor(col_main, 0.6), pch = 16, cex = 0.6, sub.caption = "")
}, w = 10, h = 8)

# Number of outliers, leverage, cooks distance and maximum cook distance
n = nobs(best_model); k = length(coef(best_model)) - 1
r_stu = rstudent(best_model); h = hatvalues(best_model); cd = cooks.distance(best_model)

c(outliers = sum(abs(r_stu) > 3),
  leverage = sum(h > 2*(k+1)/n),
  cook     = sum(cd > 4/(n-k-1)),
  cook_max = max(cd))

# Residual standard error with and without outliers:
out   = which(abs(rstudent(best_model)) > 3)
m_sin = lm(formula(best_model), data = df_model[-out, ])
c(sigma_con = sigma(best_model), sigma_sin = sigma(m_sin))  # sigma goes down without the outliers

# Check coefficients to decide if we eliminate outliers:
round(cbind(con = coef(best_model), sin = coef(m_sin))[1:15, ], 3)
cf = cbind(con = coef(best_model), sin = coef(m_sin))
d  = abs(cf[, "sin"] - cf[, "con"])
round(max(d), 3)                  # Maximum change in a coef
names(which.max(d))               # Which is the coef that changes most
sum(d > 2 * summary(best_model)$coefficients[, "Std. Error"])   # How many coefs change more than 2 times their std error

# We conclude that outliers must stay in the model, because despite lowering sigma they almost don't change the model,
# so the change in sigma is because we are eliminating the worst predictions, not because the model is improving itself.

# Change of each coefficient measured in standard errors
se       = summary(best_model)$coefficients[, "Std. Error"]
shift_se = d / se
round(max(shift_se), 3)            # maximum shift in SE
names(which.max(shift_se))         # which coefficient it is
round(quantile(shift_se, c(0.5, 0.9, 0.99)), 3)   # how the rest behave

# Does any conclusion change without the outliers?
p_con = summary(best_model)$coefficients[, 4]
p_sin = summary(m_sin)$coefficients[, 4]
sum(sign(cf[, "con"]) != sign(cf[, "sin"]))   # coefficients that change sign
sum((p_con < 0.05) != (p_sin < 0.05))         # coefficients that change significance

# Percentage of observations in each group
round(100 * c(outliers = sum(abs(r_stu) > 3),
              leverage = sum(h > 2*(k+1)/n),
              cook     = sum(cd > 4/(n-k-1))) / n, 1)
chg_sign = names(which(sign(cf[, "con"]) != sign(cf[, "sin"])))
chg_sig  = names(which((p_con < 0.05) != (p_sin < 0.05)))
idx = unique(c(chg_sign, chg_sig))
round(cbind(con = cf[idx, "con"], sin = cf[idx, "sin"],
            p_con = p_con[idx], p_sin = p_sin[idx]), 4)
round(cook_max <- max(cd), 4)      # maximum Cook's distance


#===============================================================================
# 4 .- RESULTS
#===============================================================================

# Final model:
summary(best_model)

# Final metrics:
summary(best_model)$adj.r.squared # Adjusted R^2
summary(best_model)$r.squared # Normal R^2
cv_rmse(formula = formula(best_model), data = df_raw) # CV RMSE of the final model
rmse_in_no_floor = sqrt(mean((df_model$log_rent - fitted(best_model))^2)) # in-sample RMSE without lower bound
rmse_in_floor    = sqrt(mean((df_model$log_rent - pmax(fitted(best_model), log(400)))^2)) # in-sample RMSE with predictions truncated at log(400)
rmse_cv_no_floor = mean(sapply(1:5, function(s) cv_rmse(formula(best_model), df_raw, seed = s))) # 10-fold CV RMSE (mean of 5 seeds) without lower bound
rmse_cv_floor    = mean(sapply(1:5, function(s) cv_rmse(formula(best_model), df_raw, seed = s, trunc = TRUE))) # 10-fold CV RMSE (mean of 5 seeds) with lower bound
c(rmse_in_no_floor = rmse_in_no_floor, rmse_in_floor = rmse_in_floor, rmse_cv_no_floor = rmse_cv_no_floor, rmse_cv_floor = rmse_cv_floor) # the four final RMSE values together
length(coef(best_model)) # number of coefficients of the final model (48)


#===============================================================================
# 5 .- MODEL INTERPRETATION
#===============================================================================

# 5.1 .- Variables that affect the most to the price:
importance_vars = c("rooms", "bathrooms", "floor", "elevator", "parking", "terrace", "furnished", "ac",
                    "building_age", "energy_cert", "district", "metro_missing", "log_surface_m2",
                    "log_metro_dist_m", "surface_min", "metro_nearby")

# Additive model (without interactions) to measure the contribution of each variable
m_add = update(best_model, . ~ . - floor:elevator - district:log_surface_m2)
terms_add = attr(terms(m_add), "term.labels")
tss = sum((df_model$log_rent - mean(df_model$log_rent))^2)

unique_contrib = sapply(importance_vars, function(v) {
  keep = terms_add[!grepl(paste0("\\b", v, "\\b"), terms_add)]
  m = lm(reformulate(keep, response = "log_rent"), data = df_model)
  (deviance(m) - deviance(m_add)) / tss
})

alone = sapply(importance_vars, function(v) {
  t = terms_add[grepl(paste0("\\b", v, "\\b"), terms_add)]
  summary(lm(reformulate(t, response = "log_rent"), data = df_model))$r.squared
})

importance_table = round(cbind("Unique R2" = unique_contrib, "Alone R2" = alone)[order(-unique_contrib), ], 3)
importance_table   # R2 unique is what we lose when taking out that variable and mantaining the others
                   # R2 alone is the R^2 of a model with only that variable


# 5.2 .- Characteristics of cheaper and more expensive rents:

q = quantile(df$rent, c(0.10, 0.90))
df$group = factor(ifelse(df$rent <= q[1], "Cheap", ifelse(df$rent >= q[2], "Expensive", "Mid")),
                  levels = c("Cheap", "Mid", "Expensive"))

profile_vars = c("rent", "surface_m2", "rooms", "bathrooms", "floor", "metro_dist_m", "building_age",
                 "elevator", "parking", "terrace", "furnished", "ac")
profile = round(sapply(split(df[, profile_vars], df$group), colMeans, na.rm = TRUE), 2)
profile

extremes = df[df$group != "Mid", ]
extremes$group = droplevels(extremes$group)

cont_vars = c("surface_m2", "rooms", "bathrooms", "floor", "metro_dist_m",
              "building_age", "total_rooms", "n_photos", "listing_days")
var_labels = c(surface_m2 = "Surface (m²)", rooms = "Rooms", bathrooms = "Bathrooms",
               floor = "Floor", metro_dist_m = "Distance to metro (m)",
               building_age = "Building age (years)", total_rooms = "Total rooms",
               n_photos = "Number of photos", listing_days = "Days listed")

save_base("16_box_cheap_vs_expensive", function() {
  par(mfrow = c(3, 3))
  for (v in cont_vars) {
    boxplot(extremes[[v]] ~ extremes$group, col = c(col_cheap, col_exp), border = "grey30",
            main = paste(var_labels[v], "by rent group"), cex.main = 0.9,
            xlab = "Rent group", ylab = var_labels[v])
  }
}, w = 10, h = 9)

bin_vars = c("elevator", "parking", "terrace", "furnished", "ac")
bin_pct = sapply(bin_vars, function(v) tapply(extremes[[v]], extremes$group, mean) * 100)

save_base("17_bar_features_cheap_vs_expensive", function() {
  barplot(bin_pct, beside = TRUE, col = c(col_cheap, col_exp), border = "grey30", ylim = c(0, 100),
          main = "Percentage of apartments with each feature", xlab = "Apartment feature",
          ylab = "% of apartments",
          legend.text = rownames(bin_pct), args.legend = list(x = "topright", title = "Rent group"))
}, w = 9, h = 6)


#===============================================================================
# 6 .- FINAL PREDICTIONS:
#===============================================================================

X_test = read.csv("test_1.csv", stringsAsFactors = TRUE)
ids = X_test$id
X_test = X_test[, names(X_train)]

# Same factor levels in test as in train
for (v in names(X_train)[sapply(X_train, is.factor)])
X_test[[v]] = factor(X_test[[v]], levels = levels(X_train[[v]]))

test_clean = prepro(train_data = X_train, X_obj = X_test)
stopifnot(!any(c("n_photos", "total_rooms", "listing_days", "photos_missing") %in% names(coef(best_model)))) # stops if best_model is not the final model (the 4 removed variables must not be in it)
pred_log   = pmax(predict(best_model, newdata = test_clean), log(400)) # lower bound: the minimum rent in train is 400 euros
stopifnot(!anyNA(pred_log), length(pred_log) == length(ids)) # stops if there are NA predictions or their number does not match the test ids
c(train = mean(fitted(best_model) < log(400)), test = mean(predict(best_model, newdata = test_clean) < log(400))) # share of predictions below 400 euros in train and test (before the lower bound)

summary(pred_log); anyNA(pred_log)  # Check that they look like the train data
summary(log(df$rent)) 

sub = data.frame(id = ids, rent_pred = exp(pred_log))
write.csv(sub, "predicted_prices.csv", row.names = FALSE) # Final predictions
write.xlsx(sub, "predicted_prices.xlsx")
