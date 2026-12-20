#!/usr/bin/env python3
"""
Machine Learning for Analytics
Day 108 | Data Analytics Learning Journey

This dependency-free reference implementation demonstrates the central
workflow in the lesson. It uses deterministic sample data so results can be
reproduced, inspected, and modified without downloading a dataset.

Runtime: Python 3.9+
External dependencies: None
"""

from __future__ import annotations

import math
import statistics
from collections import defaultdict
from typing import Iterable, Sequence

TITLE = "End-to-End Analytics Capstone II"
MODE = "experiment"
# Columns: id, study_hours, practice_sessions, assessment_score, cohort_code
DATA = [[1,55,4,120,0],[2,60,5,125,0],[3,58,3,118,0],[4,62,6,128,0],[5,57,4,122,0],[6,61,7,130,0],[7,56,4,126,1],[8,61,5,133,1],[9,59,3,125,1],[10,63,6,138,1],[11,58,4,129,1],[12,62,7,140,1]]

def mean(values: Sequence[float]) -> float:
    """Return the arithmetic mean and reject an empty input."""
    if not values:
        raise ValueError("Cannot calculate a mean from an empty sequence.")
    return sum(values) / len(values)

def fit_line(rows, x_col: int = 1, y_col: int = 3):
    """Fit y = intercept + slope*x by ordinary least squares."""
    if len(rows) < 2:
        raise ValueError("At least two records are required for regression.")
    xs = [float(row[x_col]) for row in rows]
    ys = [float(row[y_col]) for row in rows]
    x_bar, y_bar = mean(xs), mean(ys)
    denominator = sum((x - x_bar) ** 2 for x in xs)
    if denominator == 0:
        raise ValueError("The predictor has no variation.")
    slope = sum((x - x_bar) * (y - y_bar) for x, y in zip(xs, ys)) / denominator
    return y_bar - slope * x_bar, slope

def mae(actual, predicted) -> float:
    if len(actual) != len(predicted) or not actual:
        raise ValueError("MAE needs equally sized, non-empty sequences.")
    return mean([abs(a - p) for a, p in zip(actual, predicted)])

def sigmoid(value: float) -> float:
    # Clamp extreme values to avoid numeric overflow in exp().
    value = max(-35.0, min(35.0, value))
    return 1.0 / (1.0 + math.exp(-value))

def fit_logistic(rows, label_col: int = 3, epochs: int = 1600, learning_rate: float = 0.12):
    """Small batch-gradient logistic regression on columns 1 and 2."""
    if len(rows) < 4:
        raise ValueError("Logistic regression needs at least four observations.")
    if any(row[label_col] not in (0, 1) for row in rows):
        raise ValueError("The selected target column must contain only 0/1 labels.")
    scale_x = max(1.0, max(abs(row[1]) for row in rows))
    scale_z = max(1.0, max(abs(row[2]) for row in rows))
    weights = [0.0, 0.0, 0.0]
    for _ in range(epochs):
        gradients = [0.0, 0.0, 0.0]
        for row in rows:
            x, z, target = row[1] / scale_x, row[2] / scale_z, row[label_col]
            probability = sigmoid(weights[0] + weights[1] * x + weights[2] * z)
            error = probability - target
            gradients[0] += error
            gradients[1] += error * x
            gradients[2] += error * z
        for j in range(3):
            weights[j] -= learning_rate * gradients[j] / len(rows)
    return weights, scale_x, scale_z

def logistic_probability(row, model) -> float:
    weights, scale_x, scale_z = model
    return sigmoid(weights[0] + weights[1] * row[1] / scale_x + weights[2] * row[2] / scale_z)

def kmeans(points, k: int, iterations: int = 50):
    """Deterministic K-Means for two numeric features."""
    if k < 1 or len(points) < k:
        raise ValueError("K must be positive and no larger than the point count.")
    centers = [list(point) for point in points[:k]]
    labels = [0] * len(points)
    for _ in range(iterations):
        for i, point in enumerate(points):
            labels[i] = min(range(k), key=lambda j: (
                (point[0] - centers[j][0]) ** 2 + (point[1] - centers[j][1]) ** 2
            ))
        updated = []
        for cluster in range(k):
            members = [points[i] for i, label in enumerate(labels) if label == cluster]
            updated.append([
                mean([p[0] for p in members]) if members else centers[cluster][0],
                mean([p[1] for p in members]) if members else centers[cluster][1],
            ])
        if updated == centers:
            break
        centers = updated
    return labels, centers

def fit_stump(rows, feature_col: int, target_col: int = 3):
    """Fit one depth-one regression tree using a midpoint split."""
    values = [row[feature_col] for row in rows]
    threshold = (min(values) + max(values)) / 2.0
    left = [row[target_col] for row in rows if row[feature_col] <= threshold]
    right = [row[target_col] for row in rows if row[feature_col] > threshold]
    return threshold, mean(left) if left else mean([r[target_col] for r in rows]), mean(right) if right else mean([r[target_col] for r in rows])

def stump_predict(row, feature_col: int, stump) -> float:
    threshold, left_value, right_value = stump
    return left_value if row[feature_col] <= threshold else right_value

def main() -> None:
    print(f"DAY 119: {TITLE}")
    print("=" * (len(TITLE) + 9))
    print(f"Observations: {len(DATA)}")
    if MODE == "ml":
        train, test = DATA[:-3], DATA[-3:]
        intercept, slope = fit_line(train)
        predictions = [intercept + slope * row[1] for row in test]
        actual = [row[3] for row in test]
        cutoff = mean([row[3] for row in train])
        correct = sum((p >= cutoff) == (a >= cutoff) for p, a in zip(predictions, actual))
        labels, centers = kmeans([[r[1], r[2]] for r in DATA], 3)
        print(f"Regression: intercept={intercept:.3f}, slope={slope:.3f}")
        print(f"Holdout MAE={mae(actual, predictions):.3f}; classification accuracy={correct/len(test):.3f}")
        print(f"K-Means cluster sizes={[labels.count(i) for i in range(3)]}; centers={centers}")
    elif MODE == "prediction":
        train, test = DATA[:-3], DATA[-3:]
        intercept, slope = fit_line(train)
        predictions = [intercept + slope * row[1] for row in test]
        actual = [row[3] for row in test]
        baseline = mean([row[3] for row in train])
        print(f"Chronological holdout periods: {[int(r[1]) for r in test]}")
        print(f"Model MAE={mae(actual,predictions):.3f}; mean-baseline MAE={mae(actual,[baseline]*len(test)):.3f}")
        rolling_errors = []
        for end in range(4, len(DATA)):
            historical = DATA[:end]
            a, b = fit_line(historical)
            next_row = DATA[end]
            rolling_errors.append(abs(next_row[3] - (a + b * next_row[1])))
        print(f"Expanding-window one-step MAE={mean(rolling_errors):.3f}")
    elif MODE == "churn":
        model = fit_logistic(DATA, label_col=3)
        threshold = 0.50
        tp = tn = fp = fn = 0
        for row in DATA:
            predicted = logistic_probability(row, model) >= threshold
            actual = row[3] == 1
            tp += int(actual and predicted); tn += int((not actual) and (not predicted))
            fp += int((not actual) and predicted); fn += int(actual and (not predicted))
            print(f"customer={int(row[0]):2d} probability={logistic_probability(row,model):.3f}")
        precision = tp / (tp + fp) if tp + fp else 0.0
        recall = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2*precision*recall/(precision+recall) if precision+recall else 0.0
        print(f"Confusion matrix TP={tp}, TN={tn}, FP={fp}, FN={fn}")
        print(f"Precision={precision:.3f}; recall={recall:.3f}; F1={f1:.3f}")
    elif MODE == "segmentation":
        labels, centers = kmeans([[r[1],r[2]] for r in DATA], 3)
        for cluster in range(3):
            members = [DATA[i] for i,label in enumerate(labels) if label == cluster]
            print(f"Cluster {cluster}: customers={[int(r[0]) for r in members]}, "
                  f"mean_sessions={mean([r[1] for r in members]):.2f}, "
                  f"mean_spend={mean([r[2] for r in members]):.2f}, "
                  f"mean_value={mean([r[3] for r in members]):.2f}")
        print(f"Centroids={centers}")
    elif MODE == "advanced_ml":
        stumps = [fit_stump(DATA, 1), fit_stump(DATA, 2)]
        predictions = [(stump_predict(row,1,stumps[0])+stump_predict(row,2,stumps[1]))/2 for row in DATA]
        baseline = mean([r[3] for r in DATA])
        model_error = mae([r[3] for r in DATA], predictions)
        baseline_error = mae([r[3] for r in DATA], [baseline]*len(DATA))
        print(f"Two-stump ensemble MAE={model_error:.3f}; mean baseline MAE={baseline_error:.3f}")
        for feature in (1,2):
            shuffled = DATA[1:] + DATA[:1]
            perturbed = [list(r) for r in DATA]
            for i,row in enumerate(perturbed):
                row[feature] = shuffled[i][feature]
            error = mae([r[3] for r in DATA],
                        [(stump_predict(row,1,stumps[0])+stump_predict(row,2,stumps[1]))/2 for row in perturbed])
            print(f"Permutation diagnostic for feature column {feature}: MAE increase={error-model_error:.3f}")

    elif MODE == "experiment":
        control = [r[3] for r in DATA if r[4] == 0]
        treatment = [r[3] for r in DATA if r[4] == 1]
        if len(control)<2 or len(treatment)<2: raise ValueError("Each group needs at least two outcomes.")
        difference = mean(treatment)-mean(control)
        standard_error = math.sqrt(statistics.variance(control)/len(control)+statistics.variance(treatment)/len(treatment))
        lower, upper = difference-1.96*standard_error, difference+1.96*standard_error
        z_score = difference/standard_error if standard_error else 0.0
        approximate_p = math.erfc(abs(z_score)/math.sqrt(2))
        print(f"Control n={len(control)} mean={mean(control):.2f}; treatment n={len(treatment)} mean={mean(treatment):.2f}")
        print(f"Treatment minus control={difference:.2f}; SE={standard_error:.3f}")
        print(f"95% normal-approximation interval=[{lower:.2f}, {upper:.2f}]")
        print(f"Approximate two-sided p-value={approximate_p:.4f}")
        print("Decision requires practical-effect, power, guardrail, and randomization checks.")
    print("Educational implementation; validate source contracts and business rules before production use.")

if __name__ == "__main__":
    main()
