"use strict";

/**
 * Machine Learning for Analytics
 * Day 108 | Data Analytics Learning Journey
 * Node.js 18+, built-in APIs only. Deterministic data keeps the exercise reproducible.
 * Columns: id, study_hours, practice_sessions, assessment_score, cohort_code
 */

const MODE = "segmentation";
const DATA = [[1,2,120,600,1],[2,3,135,650,1],[3,8,480,2400,2],[4,9,510,2600,2],[5,4,160,800,1],[6,12,720,3900,3],[7,11,680,3600,3],[8,2,100,520,1],[9,7,430,2100,2],[10,13,760,4200,3],[11,8,455,2250,2],[12,12,700,3800,3]];

function mean(values) {
    if (values.length === 0) throw new Error("Cannot average an empty collection.");
    return values.reduce((sum, value) => sum + value, 0) / values.length;
}

function fitLine(rows, xColumn = 1, yColumn = 3) {
    if (rows.length < 2) throw new Error("At least two records are required.");
    const xs = rows.map(row => row[xColumn]);
    const ys = rows.map(row => row[yColumn]);
    const xMean = mean(xs), yMean = mean(ys);
    const denominator = xs.reduce((sum, x) => sum + (x-xMean)**2, 0);
    if (denominator === 0) throw new Error("Predictor has no variation.");
    const slope = xs.reduce((sum,x,i) => sum+(x-xMean)*(ys[i]-yMean),0)/denominator;
    return { intercept:yMean-slope*xMean, slope };
}

function mae(actual, predicted) {
    if (actual.length === 0 || actual.length !== predicted.length) {
        throw new Error("MAE requires equally sized non-empty arrays.");
    }
    return mean(actual.map((value,index)=>Math.abs(value-predicted[index])));
}

function sigmoid(value) {
    const bounded = Math.max(-35, Math.min(35, value));
    return 1/(1+Math.exp(-bounded));
}

function fitLogistic(rows, labelColumn = 3, epochs = 1600, learningRate = 0.12) {
    if (rows.length < 4 || rows.some(row => ![0,1].includes(row[labelColumn]))) {
        throw new Error("Logistic regression needs at least four binary-labelled rows.");
    }
    const scaleX = Math.max(1,...rows.map(row=>Math.abs(row[1])));
    const scaleZ = Math.max(1,...rows.map(row=>Math.abs(row[2])));
    const weights = [0,0,0];
    for (let epoch=0; epoch<epochs; epoch++) {
        const gradients = [0,0,0];
        for (const row of rows) {
            const x=row[1]/scaleX, z=row[2]/scaleZ;
            const error=sigmoid(weights[0]+weights[1]*x+weights[2]*z)-row[labelColumn];
            gradients[0]+=error; gradients[1]+=error*x; gradients[2]+=error*z;
        }
        for (let j=0;j<3;j++) weights[j]-=learningRate*gradients[j]/rows.length;
    }
    return {weights,scaleX,scaleZ};
}

function probability(row, model) {
    const {weights,scaleX,scaleZ}=model;
    return sigmoid(weights[0]+weights[1]*row[1]/scaleX+weights[2]*row[2]/scaleZ);
}

function kmeans(points, k, iterations = 50) {
    if (k < 1 || points.length < k) throw new Error("Invalid K-Means configuration.");
    let centers=points.slice(0,k).map(point=>[...point]);
    let labels=Array(points.length).fill(0);
    for (let step=0;step<iterations;step++) {
        labels=points.map(point=>{
            let best=0, bestDistance=Infinity;
            centers.forEach((center,index)=>{
                const distance=(point[0]-center[0])**2+(point[1]-center[1])**2;
                if(distance<bestDistance){bestDistance=distance;best=index;}
            });
            return best;
        });
        const updated=centers.map((center,cluster)=>{
            const members=points.filter((point,index)=>labels[index]===cluster);
            return members.length ? [mean(members.map(p=>p[0])),mean(members.map(p=>p[1]))] : center;
        });
        if(JSON.stringify(updated)===JSON.stringify(centers)) break;
        centers=updated;
    }
    return {labels,centers};
}

function fitStump(rows, featureColumn, targetColumn = 3) {
    const values=rows.map(row=>row[featureColumn]);
    const threshold=(Math.min(...values)+Math.max(...values))/2;
    const left=rows.filter(row=>row[featureColumn]<=threshold).map(row=>row[targetColumn]);
    const right=rows.filter(row=>row[featureColumn]>threshold).map(row=>row[targetColumn]);
    const fallback=mean(rows.map(row=>row[targetColumn]));
    return {threshold,left: left.length?mean(left):fallback,right:right.length?mean(right):fallback};
}

function stumpPredict(row, featureColumn, stump) {
    return row[featureColumn]<=stump.threshold?stump.left:stump.right;
}

function main() {
    console.log("DAY 111: Machine Learning for Analytics");
    console.log("=".repeat(39));
    console.log("Observations:",DATA.length);
    if(MODE==="ml" || MODE==="prediction") {
        const train=DATA.slice(0,-3), test=DATA.slice(-3);
        const model=fitLine(train), predictions=test.map(row=>model.intercept+model.slope*row[1]);
        const actual=test.map(row=>row[3]);
        if(MODE==="ml") {
            const cutoff=mean(train.map(row=>row[3]));
            const accuracy=predictions.filter((p,i)=>(p>=cutoff)===(actual[i]>=cutoff)).length/test.length;
            const clusters=kmeans(DATA.map(row=>[row[1],row[2]]),3);
            console.log("Regression",model,"holdout MAE",mae(actual,predictions).toFixed(3));
            console.log("Illustrative classification accuracy",accuracy.toFixed(3));
            console.log("Cluster sizes",[0,1,2].map(k=>clusters.labels.filter(v=>v===k).length));
        } else {
            const baseline=mean(train.map(row=>row[3]));
            console.log("Chronological test periods",test.map(row=>row[1]));
            console.log("Model MAE",mae(actual,predictions).toFixed(3),
                "baseline MAE",mae(actual,test.map(()=>baseline)).toFixed(3));
            const errors=[];
            for(let end=4;end<DATA.length;end++){
                const fit=fitLine(DATA.slice(0,end)), next=DATA[end];
                errors.push(Math.abs(next[3]-(fit.intercept+fit.slope*next[1])));
            }
            console.log("Expanding-window MAE",mean(errors).toFixed(3));
        }
    } else if(MODE==="churn") {
        const model=fitLogistic(DATA), counts={tp:0,tn:0,fp:0,fn:0};
        DATA.forEach(row=>{
            const predicted=probability(row,model)>=0.5, actual=row[3]===1;
            if(actual&&predicted)counts.tp++; else if(!actual&&!predicted)counts.tn++;
            else if(!actual&&predicted)counts.fp++; else counts.fn++;
            console.log("Customer",row[0],"risk",probability(row,model).toFixed(3));
        });
        const precision=counts.tp/(counts.tp+counts.fp)||0;
        const recall=counts.tp/(counts.tp+counts.fn)||0;
        const f1=precision+recall?2*precision*recall/(precision+recall):0;
        console.log("Confusion matrix",counts,"precision",precision.toFixed(3),
            "recall",recall.toFixed(3),"F1",f1.toFixed(3));
    } else if(MODE==="segmentation") {
        const result=kmeans(DATA.map(row=>[row[1],row[2]]),3);
        for(let k=0;k<3;k++){
            const members=DATA.filter((row,i)=>result.labels[i]===k);
            if(members.length) console.log("Cluster",k,"customers",members.map(r=>r[0]),
                "mean sessions",mean(members.map(r=>r[1])).toFixed(2),
                "mean spend",mean(members.map(r=>r[2])).toFixed(2),
                "mean value",mean(members.map(r=>r[3])).toFixed(2));
        }
        console.log("Centroids",result.centers);
    } else if(MODE==="advanced_ml") {
        const stumps=[fitStump(DATA,1),fitStump(DATA,2)];
        const predict=row=>(stumpPredict(row,1,stumps[0])+stumpPredict(row,2,stumps[1]))/2;
        const actual=DATA.map(row=>row[3]), predictions=DATA.map(predict);
        const baseline=mean(actual);
        console.log("Two-stump ensemble MAE",mae(actual,predictions).toFixed(3),
            "mean baseline MAE",mae(actual,actual.map(()=>baseline)).toFixed(3));
        for(const feature of [1,2]){
            const shuffled=DATA.slice(1).concat(DATA.slice(0,1));
            const perturbed=DATA.map((row,i)=>row.map((v,j)=>j===feature?shuffled[i][j]:v));
            console.log("Permutation MAE increase for column",feature,
                (mae(actual,perturbed.map(predict))-mae(actual,predictions)).toFixed(3));
        }
    }
    console.log("Educational sample only: validate on larger, representative data before use.");
}

main();
