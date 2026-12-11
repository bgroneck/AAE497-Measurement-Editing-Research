function statistic = filterQuadraticStatistic(error, covariance)
% Raw quadratic statistic; invalid/non-positive-definite P yields NaN.
statistic=nan(size(error,1),1);
for i=1:size(error,1)
    P=squeeze(covariance(i,:,:)); P=(P+P')/2;
    if any(~isfinite(P),'all') || any(~isfinite(error(i,:))), continue; end
    [L,flag]=chol(P,'lower');
    if flag==0
        whitened=L\error(i,:)'; statistic(i)=sum(whitened.^2);
    end
end
end
