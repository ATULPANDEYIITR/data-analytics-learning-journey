# Customer Segmentation

## 1. Project Overview

Day 111 demonstrates customer segmentation through K-Means clustering and business profiling. Python, JavaScript, C++17, and Java 17 implement the iterative clustering algorithm with standard libraries. PostgreSQL provides a transparent quantile-band profiling workflow; it is not presented as a native K-Means engine.

## 2. Learning Objective

Create interpretable customer groups using behavioral features, understand the mechanics of K-Means, and profile the resulting clusters for business use.

## 3. Business Problem

Customers differ in usage, spending, value, and service needs. A single average customer can hide groups with very different behaviours. Segmentation creates a compact view of these differences so that product, service, and marketing teams can investigate suitable actions.

The standard-library examples run deterministic two-dimensional K-Means on sessions and average spend. They assign each customer to the nearest centroid, update centers, and summarize membership. SQL provides an NTILE-based profiling query as a practical SQL-only proxy, not a claim to implement K-Means.

## 4. Core Concepts

### 4.1 Concept 1

Segmentation groups observations that are similar under a selected distance measure. The features and distance metric define what similar means.

### 4.2 Concept 2

K-Means alternates between assigning each point to its nearest centroid and recalculating each centroid as the mean of its assigned points.

### 4.3 Concept 3

Scaling matters because a feature with a large numeric range can dominate Euclidean distance. Fit scaling rules consistently and inspect the original units when describing segments.

### 4.4 Concept 4

The number of clusters is a modelling choice. Use inertia, silhouette score, stability, business usefulness, and interpretability rather than choosing a value solely because a plot looks attractive.

### 4.5 Concept 5

A cluster label is arbitrary. Cluster 0 is not inherently better than cluster 1; build profiles from feature distributions and validate them with stakeholders.

## 5. Dataset and Data Dictionary

The sample contains 12 synthetic customer observations.

| Column | Meaning |
|---|---|
| `id` | Customer identifier. |
| `monthly_sessions` | Number of sessions during the observation window. |
| `average_spend` | Average customer spend in the same currency unit. |
| `lifetime_value` | Example cumulative customer value. |
| `region_code` | Numeric region category, retained for profiling and not used as a distance feature. |

The source code applies K-Means to sessions and spend. Both inputs are numeric; the region code is not treated as a continuous measurement.

## 6. K-Means Workflow

1. Select numeric features that reflect the business question.
2. Check units, missing values, outliers, and feature ranges.
3. Standardize features when their scales differ materially.
4. Choose a candidate value for `k`.
5. Initialize centroids.
6. Assign each customer to its nearest centroid using Euclidean distance.
7. Recalculate each centroid from the assigned observations.
8. Repeat assignment and update until assignments or centers stabilize.
9. Profile clusters using original business units.
10. Validate usefulness and stability before activating a segment.

The implementation uses deterministic starting centers to make the sample reproducible. Empty clusters retain their prior center rather than causing division by zero.

## 7. SQL Profiling

The SQL script creates separate tercile bands with `NTILE(3)`. These bands are easy to explain and can be useful for exploratory reporting. They are not K-Means: they do not minimize within-cluster squared distance and do not jointly optimize feature combinations. The script also reports feature ranges so that scale effects are visible.

## 8. How to Run

**Python**
```bash
python day_111_customer_segmentation.py
```

**JavaScript**
```bash
node day_111_customer_segmentation.js
```

**C++17**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_111_customer_segmentation.cpp -o day_111
./day_111
```

**Java 17**
```bash
javac day_111_customer_segmentation.java
java Day111CustomerSegmentation
```

**PostgreSQL**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_111_customer_segmentation.sql
```

## 9. Interpreting the Output

Use the cluster profile to describe behavior, such as high-engagement/high-spend or low-engagement/low-spend. Avoid assigning personas based only on the centroid; inspect spread, outliers, stability, and business outcomes.

A useful segment should be sizeable enough to understand, stable enough to act on, distinguishable from other segments, and connected to a clear business decision. Cluster numbers have no ordinal meaning.

## 10. Validation and Limitations

The sample uses two unscaled features and deterministic starting centers for clarity. K-Means assumes roughly compact numeric clusters, is sensitive to outliers, and may not suit non-spherical or mixed-type data. SQL NTILE bands are not equivalent to a clustering algorithm.

Inspect sensitivity to feature choices, standardization, outliers, initialization, and the selected number of clusters. Check that each segment can be explained without implying unsupported customer traits.

## 11. Further Experiments

Standardize features, test several values of k, calculate silhouette scores, compare hierarchical clustering and DBSCAN, validate cluster stability, and document segment activation rules.

Compare K-Means with hierarchical clustering and DBSCAN. For mixed numeric and categorical data, select a suitable distance measure or a method designed for mixed features. Track segment membership changes over time.

## 12. Files

- `day_111_customer_segmentation.py`: Python K-Means and cluster profiles.
- `day_111_customer_segmentation.js`: JavaScript implementation.
- `day_111_customer_segmentation.cpp`: C++17 implementation.
- `day_111_customer_segmentation.java`: Java 17 implementation.
- `day_111_customer_segmentation.sql`: PostgreSQL quantile bands, profiling, and scale checks.
- `README.md`: Learning guide, data dictionary, method, execution, interpretation, and limitations.
