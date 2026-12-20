// Machine Learning for Analytics
// Day 108 | Data Analytics Learning Journey
// C++17, standard library only. Columns: id, study_hours, practice_sessions, assessment_score, cohort_code

#include <algorithm>
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <numeric>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>
#include <map>

using Row = std::array<double, 5>;
const std::string MODE = "warehouse";
const std::vector<Row> DATA = {
    Row{1.0, 501.0, 1.0, 120.0, 1.0},
    Row{2.0, 502.0, 1.0, 80.0, 1.0},
    Row{3.0, 501.0, 2.0, 140.0, 2.0},
    Row{4.0, 503.0, 2.0, 210.0, 1.0},
    Row{5.0, 504.0, 3.0, 90.0, 1.0},
    Row{6.0, 502.0, 1.0, 110.0, 2.0},
    Row{7.0, 501.0, 2.0, 160.0, 3.0},
    Row{8.0, 505.0, 3.0, 175.0, 1.0},
    Row{9.0, 503.0, 2.0, 95.0, 2.0},
    Row{10.0, 504.0, 3.0, 130.0, 2.0}
};

double mean(const std::vector<double>& values) {
    if (values.empty()) throw std::invalid_argument("Cannot average empty data.");
    return std::accumulate(values.begin(), values.end(), 0.0) / values.size();
}

std::pair<double,double> fitLine(const std::vector<Row>& rows, int xCol=1, int yCol=3) {
    if (rows.size()<2) throw std::invalid_argument("At least two rows required.");
    std::vector<double> xs,ys;
    for (const auto& r:rows){xs.push_back(r[xCol]);ys.push_back(r[yCol]);}
    const double xm=mean(xs), ym=mean(ys);
    double denominator=0,numerator=0;
    for(size_t i=0;i<xs.size();++i){denominator+=std::pow(xs[i]-xm,2);numerator+=(xs[i]-xm)*(ys[i]-ym);}
    if(denominator==0) throw std::invalid_argument("Predictor has no variation.");
    const double slope=numerator/denominator;
    return {ym-slope*xm,slope};
}

double mae(const std::vector<double>& actual,const std::vector<double>& predicted){
    if(actual.empty()||actual.size()!=predicted.size())throw std::invalid_argument("Invalid MAE inputs.");
    double total=0;for(size_t i=0;i<actual.size();++i)total+=std::abs(actual[i]-predicted[i]);
    return total/actual.size();
}

double sigmoid(double value){
    value=std::max(-35.0,std::min(35.0,value));
    return 1.0/(1.0+std::exp(-value));
}

struct LogisticModel { double b0,b1,b2,sx,sz; };
LogisticModel fitLogistic(const std::vector<Row>& rows,int labelCol=3){
    if(rows.size()<4)throw std::invalid_argument("At least four rows required.");
    double sx=1,sz=1;
    for(const auto&r:rows){sx=std::max(sx,std::abs(r[1]));sz=std::max(sz,std::abs(r[2]));if(r[labelCol]!=0&&r[labelCol]!=1)throw std::invalid_argument("Target must be binary.");}
    double b0=0,b1=0,b2=0;
    for(int epoch=0;epoch<1600;++epoch){
        double g0=0,g1=0,g2=0;
        for(const auto&r:rows){double x=r[1]/sx,z=r[2]/sz;double error=sigmoid(b0+b1*x+b2*z)-r[labelCol];g0+=error;g1+=error*x;g2+=error*z;}
        b0-=0.12*g0/rows.size();b1-=0.12*g1/rows.size();b2-=0.12*g2/rows.size();
    }
    return {b0,b1,b2,sx,sz};
}
double probability(const Row&r,const LogisticModel&m){return sigmoid(m.b0+m.b1*r[1]/m.sx+m.b2*r[2]/m.sz);}

std::vector<int> kmeans(const std::vector<Row>& rows,int k){
    if(k<1||rows.size()<static_cast<size_t>(k))throw std::invalid_argument("Invalid K-Means configuration.");
    std::vector<std::array<double,2>> centers;
    for(int i=0;i<k;++i)centers.push_back({rows[i][1],rows[i][2]});
    std::vector<int> labels(rows.size(),0);
    for(int step=0;step<50;++step){
        for(size_t i=0;i<rows.size();++i){
            double best=1e300;int bestIndex=0;
            for(int c=0;c<k;++c){double dist=std::pow(rows[i][1]-centers[c][0],2)+std::pow(rows[i][2]-centers[c][1],2);if(dist<best){best=dist;bestIndex=c;}}
            labels[i]=bestIndex;
        }
        auto updated=centers;
        for(int c=0;c<k;++c){double sx=0,sz=0;int count=0;for(size_t i=0;i<rows.size();++i)if(labels[i]==c){sx+=rows[i][1];sz+=rows[i][2];++count;}if(count){updated[c]={sx/count,sz/count};}}
        if(updated==centers)break;centers=updated;
    }
    return labels;
}

struct Stump { double threshold,left,right; };
Stump fitStump(const std::vector<Row>& rows,int feature){
    double low=rows.front()[feature],high=low,total=0;
    for(const auto&r:rows){low=std::min(low,r[feature]);high=std::max(high,r[feature]);total+=r[3];}
    double threshold=(low+high)/2,sl=0,sr=0;int nl=0,nr=0;
    for(const auto&r:rows){if(r[feature]<=threshold){sl+=r[3];++nl;}else{sr+=r[3];++nr;}}
    double fallback=total/rows.size();
    return {threshold,nl?sl/nl:fallback,nr?sr/nr:fallback};
}
double stumpPredict(const Row&r,int feature,const Stump&s){return r[feature]<=s.threshold?s.left:s.right;}

int main(){
    std::cout<<std::fixed<<std::setprecision(3);
    std::cout<<"DAY 114: Machine Learning for Analytics\nObservations: "<<DATA.size()<<"\n";
    if(MODE=="ml"||MODE=="prediction"){
        std::vector<Row> train(DATA.begin(),DATA.end()-3),test(DATA.end()-3,DATA.end());
        auto model=fitLine(train);std::vector<double> actual,predicted;
        for(const auto&r:test){actual.push_back(r[3]);predicted.push_back(model.first+model.second*r[1]);}
        std::cout<<"Linear model intercept="<<model.first<<" slope="<<model.second<<" holdout MAE="<<mae(actual,predicted)<<"\n";
        if(MODE=="ml"){
            double cutoff=0;for(const auto&r:train)cutoff+=r[3];cutoff/=train.size();int correct=0;
            for(size_t i=0;i<test.size();++i)if((predicted[i]>=cutoff)==(actual[i]>=cutoff))++correct;
            auto labels=kmeans(DATA,3);std::vector<int> sizes(3,0);for(int label:labels)++sizes[label];
            std::cout<<"Illustrative classification accuracy="<<static_cast<double>(correct)/test.size()<<" K-Means sizes="<<sizes[0]<<","<<sizes[1]<<","<<sizes[2]<<"\n";
        } else {
            double baseline=0;for(const auto&r:train)baseline+=r[3];baseline/=train.size();
            std::vector<double> base(test.size(),baseline);
            std::cout<<"Training-mean baseline MAE="<<mae(actual,base)<<" (chronological split)\n";
        }
    } else if(MODE=="churn"){
        auto model=fitLogistic(DATA);int tp=0,tn=0,fp=0,fn=0;
        for(const auto&r:DATA){bool p=probability(r,model)>=0.5,a=r[3]==1;if(a&&p)++tp;else if(!a&&!p)++tn;else if(!a&&p)++fp;else ++fn;}
        double precision=tp+fp?static_cast<double>(tp)/(tp+fp):0,recall=tp+fn?static_cast<double>(tp)/(tp+fn):0;
        double f1=precision+recall?2*precision*recall/(precision+recall):0;
        std::cout<<"TP="<<tp<<" TN="<<tn<<" FP="<<fp<<" FN="<<fn<<" precision="<<precision<<" recall="<<recall<<" F1="<<f1<<"\n";
    } else if(MODE=="segmentation"){
        auto labels=kmeans(DATA,3);
        for(int c=0;c<3;++c){double sx=0,sz=0,sy=0;int n=0;for(size_t i=0;i<DATA.size();++i)if(labels[i]==c){sx+=DATA[i][1];sz+=DATA[i][2];sy+=DATA[i][3];++n;}if(n)std::cout<<"Cluster "<<c<<" n="<<n<<" avg_x="<<sx/n<<" avg_z="<<sz/n<<" avg_value="<<sy/n<<"\n";}
    } else if(MODE=="advanced_ml"){
        Stump a=fitStump(DATA,1),b=fitStump(DATA,2);std::vector<double> actual,pred,base;
        double targetMean=0;for(const auto&r:DATA)targetMean+=r[3];targetMean/=DATA.size();
        for(const auto&r:DATA){actual.push_back(r[3]);pred.push_back((stumpPredict(r,1,a)+stumpPredict(r,2,b))/2);base.push_back(targetMean);}
        std::cout<<"Two-stump ensemble MAE="<<mae(actual,pred)<<" mean baseline MAE="<<mae(actual,base)<<"\n";
        std::cout<<"Stump thresholds: tenure="<<a.threshold<<" usage="<<b.threshold<<"\n";
    }

    else if(MODE=="warehouse"){
        struct Version{int customer,region,start,end;bool current;};
        std::vector<Version> versions;std::map<int,int> active;std::map<int,double> revenue;
        for(const auto&r:DATA){int order=static_cast<int>(r[0]),customer=static_cast<int>(r[1]),region=static_cast<int>(r[2]);
            auto it=active.find(customer);
            if(it==active.end()){versions.push_back({customer,region,order,0,true});active[customer]=static_cast<int>(versions.size())-1;}
            else if(versions[it->second].region!=region){versions[it->second].end=order-1;versions[it->second].current=false;
                versions.push_back({customer,region,order,0,true});active[customer]=static_cast<int>(versions.size())-1;}
        }
        for(const auto&r:DATA){int order=static_cast<int>(r[0]),customer=static_cast<int>(r[1]);
            auto it=std::find_if(versions.begin(),versions.end(),[&](const Version&v){return v.customer==customer&&v.start<=order&&(v.current||order<=v.end);});
            if(it==versions.end())throw std::runtime_error("No dimension version for fact.");
            revenue[it->region]+=r[3];}
        std::cout<<"SCD Type 2 versions="<<versions.size()<<"\n";
        for(const auto&v:versions)std::cout<<"Customer "<<v.customer<<" region "<<v.region<<" valid_from "<<v.start<<" valid_to "<<(v.current?-1:v.end)<<"\n";
        for(const auto&entry:revenue)std::cout<<"Region "<<entry.first<<" historical revenue="<<entry.second<<"\n";
    }
    std::cout<<"Educational implementation; validate source contracts and business rules before production use.\n";
    return 0;
}
