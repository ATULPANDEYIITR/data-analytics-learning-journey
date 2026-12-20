// Machine Learning for Analytics
// Day 108 | Data Analytics Learning Journey
// Java 17, standard library only. Columns: id, study_hours, practice_sessions, assessment_score, cohort_code

import java.util.*;

class Day120ExtremeAdvancedAnalyticsCapstone {
    private static final String MODE = "capstone";
    // Columns: id, x, z, target, group
    private static final double[][] DATA = {
        {1.0, 2.0, 1.0, 60.0, 1.0},
        {2.0, 4.0, 3.0, 95.0, 0.0},
        {3.0, 6.0, 5.0, 120.0, 0.0},
        {4.0, 1.0, 1.0, 45.0, 1.0},
        {5.0, 8.0, 7.0, 165.0, 0.0},
        {6.0, 3.0, 2.0, 80.0, 1.0},
        {7.0, 10.0, 9.0, 210.0, 0.0},
        {8.0, 5.0, 4.0, 110.0, 0.0},
        {9.0, 2.0, 1.0, 55.0, 1.0},
        {10.0, 12.0, 10.0, 240.0, 0.0},
        {11.0, 7.0, 6.0, 150.0, 0.0},
        {12.0, 3.0, 2.0, 75.0, 1.0}
    };

    private static double mean(double[] values) {
        if(values.length==0) throw new IllegalArgumentException("Cannot average empty data.");
        double sum=0;for(double value:values)sum+=value;return sum/values.length;
    }

    private static double[] fitLine(List<double[]> rows,int xCol,int yCol) {
        if(rows.size()<2)throw new IllegalArgumentException("At least two rows required.");
        double[] xs=new double[rows.size()],ys=new double[rows.size()];
        for(int i=0;i<rows.size();i++){xs[i]=rows.get(i)[xCol];ys[i]=rows.get(i)[yCol];}
        double xm=mean(xs),ym=mean(ys),den=0,num=0;
        for(int i=0;i<xs.length;i++){den+=Math.pow(xs[i]-xm,2);num+=(xs[i]-xm)*(ys[i]-ym);}
        if(den==0)throw new IllegalArgumentException("Predictor has no variation.");
        double slope=num/den;return new double[]{ym-slope*xm,slope};
    }

    private static double mae(double[] actual,double[] predicted) {
        if(actual.length==0||actual.length!=predicted.length)throw new IllegalArgumentException("Invalid MAE inputs.");
        double sum=0;for(int i=0;i<actual.length;i++)sum+=Math.abs(actual[i]-predicted[i]);return sum/actual.length;
    }

    private static double sigmoid(double value) {
        value=Math.max(-35,Math.min(35,value));return 1.0/(1.0+Math.exp(-value));
    }

    private static double[] fitLogistic(int labelColumn) {
        double sx=1,sz=1;
        for(double[] row:DATA){sx=Math.max(sx,Math.abs(row[1]));sz=Math.max(sz,Math.abs(row[2]));if(row[labelColumn]!=0&&row[labelColumn]!=1)throw new IllegalArgumentException("Target must be binary.");}
        double b0=0,b1=0,b2=0;
        for(int epoch=0;epoch<1600;epoch++){
            double g0=0,g1=0,g2=0;
            for(double[] row:DATA){double x=row[1]/sx,z=row[2]/sz;double error=sigmoid(b0+b1*x+b2*z)-row[labelColumn];g0+=error;g1+=error*x;g2+=error*z;}
            b0-=0.12*g0/DATA.length;b1-=0.12*g1/DATA.length;b2-=0.12*g2/DATA.length;
        }
        return new double[]{b0,b1,b2,sx,sz};
    }

    private static double probability(double[] row,double[] model) {
        return sigmoid(model[0]+model[1]*row[1]/model[3]+model[2]*row[2]/model[4]);
    }

    private static int[] kmeans(int k) {
        if(k<1||DATA.length<k)throw new IllegalArgumentException("Invalid K-Means configuration.");
        double[][] centers=new double[k][2];
        for(int i=0;i<k;i++){centers[i][0]=DATA[i][1];centers[i][1]=DATA[i][2];}
        int[] labels=new int[DATA.length];
        for(int step=0;step<50;step++){
            for(int i=0;i<DATA.length;i++){
                double best=Double.POSITIVE_INFINITY;int bestIndex=0;
                for(int c=0;c<k;c++){double distance=Math.pow(DATA[i][1]-centers[c][0],2)+Math.pow(DATA[i][2]-centers[c][1],2);if(distance<best){best=distance;bestIndex=c;}}
                labels[i]=bestIndex;
            }
            double[][] next=new double[k][2];int[] counts=new int[k];
            for(int i=0;i<DATA.length;i++){int c=labels[i];next[c][0]+=DATA[i][1];next[c][1]+=DATA[i][2];counts[c]++;}
            boolean changed=false;
            for(int c=0;c<k;c++)if(counts[c]>0){next[c][0]/=counts[c];next[c][1]/=counts[c];if(next[c][0]!=centers[c][0]||next[c][1]!=centers[c][1])changed=true;}else{next[c]=centers[c].clone();}
            centers=next;if(!changed)break;
        }
        return labels;
    }

    private static double[] fitStump(int feature) {
        double low=DATA[0][feature],high=low,total=0;
        for(double[] row:DATA){low=Math.min(low,row[feature]);high=Math.max(high,row[feature]);total+=row[3];}
        double threshold=(low+high)/2,left=0,right=0;int nl=0,nr=0;
        for(double[] row:DATA){if(row[feature]<=threshold){left+=row[3];nl++;}else{right+=row[3];nr++;}}
        double fallback=total/DATA.length;
        return new double[]{threshold,nl>0?left/nl:fallback,nr>0?right/nr:fallback};
    }

    private static double stumpPredict(double[] row,int feature,double[] stump) {
        return row[feature]<=stump[0]?stump[1]:stump[2];
    }

    public static void main(String[] args) {
        System.out.println("DAY 120: Machine Learning for Analytics");
        System.out.println("Observations: "+DATA.length);
        if(MODE.equals("ml")||MODE.equals("prediction")){
            List<double[]> train=new ArrayList<>(),test=new ArrayList<>();
            for(int i=0;i<DATA.length;i++)if(i<DATA.length-3)train.add(DATA[i]);else test.add(DATA[i]);
            double[] model=fitLine(train,1,3),actual=new double[test.size()],predicted=new double[test.size()];
            for(int i=0;i<test.size();i++){actual[i]=test.get(i)[3];predicted[i]=model[0]+model[1]*test.get(i)[1];}
            System.out.printf(Locale.ROOT,"intercept=%.3f slope=%.3f holdout MAE=%.3f%n",model[0],model[1],mae(actual,predicted));
            if(MODE.equals("ml")){
                double cutoff=0;for(double[] row:train)cutoff+=row[3];cutoff/=train.size();int correct=0;
                for(int i=0;i<actual.length;i++)if((actual[i]>=cutoff)==(predicted[i]>=cutoff))correct++;
                int[] labels=kmeans(3),sizes=new int[3];for(int label:labels)sizes[label]++;
                System.out.println("Illustrative classification accuracy="+(double)correct/actual.length+" K-Means sizes="+Arrays.toString(sizes));
            }else{
                double baseline=0;for(double[] row:train)baseline+=row[3];baseline/=train.size();
                double[] base=new double[test.size()];Arrays.fill(base,baseline);
                System.out.printf(Locale.ROOT,"Training-mean baseline MAE=%.3f (chronological split)%n",mae(actual,base));
            }
        }else if(MODE.equals("churn")){
            double[] model=fitLogistic(3);int tp=0,tn=0,fp=0,fn=0;
            for(double[] row:DATA){boolean predicted=probability(row,model)>=0.5,actual=row[3]==1;if(actual&&predicted)tp++;else if(!actual&&!predicted)tn++;else if(!actual&&predicted)fp++;else fn++;}
            double precision=tp+fp>0?(double)tp/(tp+fp):0,recall=tp+fn>0?(double)tp/(tp+fn):0;
            double f1=precision+recall>0?2*precision*recall/(precision+recall):0;
            System.out.printf(Locale.ROOT,"TP=%d TN=%d FP=%d FN=%d precision=%.3f recall=%.3f F1=%.3f%n",tp,tn,fp,fn,precision,recall,f1);
        }else if(MODE.equals("segmentation")){
            int[] labels=kmeans(3);
            for(int c=0;c<3;c++){double sx=0,sz=0,sy=0;int n=0;for(int i=0;i<DATA.length;i++)if(labels[i]==c){sx+=DATA[i][1];sz+=DATA[i][2];sy+=DATA[i][3];n++;}if(n>0)System.out.printf(Locale.ROOT,"Cluster %d size=%d avg_x=%.2f avg_spend=%.2f avg_value=%.2f%n",c,n,sx/n,sz/n,sy/n);}
        }else if(MODE.equals("advanced_ml")){
            double[] a=fitStump(1),b=fitStump(2),actual=new double[DATA.length],predicted=new double[DATA.length],baseline=new double[DATA.length];
            double targetMean=0;for(double[] row:DATA)targetMean+=row[3];targetMean/=DATA.length;
            for(int i=0;i<DATA.length;i++){actual[i]=DATA[i][3];predicted[i]=(stumpPredict(DATA[i],1,a)+stumpPredict(DATA[i],2,b))/2;baseline[i]=targetMean;}
            System.out.printf(Locale.ROOT,"Two-stump ensemble MAE=%.3f mean baseline MAE=%.3f%n",mae(actual,predicted),mae(actual,baseline));
            System.out.println("Split thresholds: feature 1="+a[0]+", feature 2="+b[0]);
        }

        else if(MODE.equals("capstone")){
            List<double[]> clean=new ArrayList<>();for(double[] row:DATA)if(row[1]>=0&&row[2]>=0&&row[3]>=0&&(row[4]==0||row[4]==1))clean.add(row);
            if(clean.size()<4)throw new IllegalArgumentException("Insufficient valid customer snapshots.");
            double revenue=0;int churned=0;for(double[] row:clean){revenue+=row[3];if(row[4]==1)churned++;}
            System.out.println("Quality gate raw="+DATA.length+" accepted="+clean.size()+" rejected="+(DATA.length-clean.size()));
            System.out.printf(Locale.ROOT,"KPIs customers=%d monthlyRevenue=%.2f averageRevenue=%.2f churnRate=%.3f%n",clean.size(),revenue,revenue/clean.size(),(double)churned/clean.size());
            double[] model=fitLogistic(4);int tp=0,fp=0;for(double[] row:clean){boolean prediction=probability(row,model)>=0.5;if(prediction&&row[4]==1)tp++;if(prediction&&row[4]==0)fp++;}
            System.out.println("Churn score diagnostics TP="+tp+" FP="+fp+" at threshold 0.50");
            int[] labels=kmeans(3),counts=new int[3];for(int i=0;i<labels.length;i++)if(clean.contains(DATA[i]))counts[labels[i]]++;
            System.out.println("Behaviour cluster sizes="+Arrays.toString(counts));
            double[] trend=fitLine(clean,1,3);double maxTenure=0;for(double[] row:clean)maxTenure=Math.max(maxTenure,row[1]);
            System.out.printf(Locale.ROOT,"Illustrative next-tenure revenue trend=%.2f%n",trend[0]+trend[1]*(maxTenure+1));
            System.out.println("Do not action individual scores without validation, policy review, and human oversight.");
        }
        System.out.println("Educational implementation; validate source contracts and business rules before production use.");
    }
}
