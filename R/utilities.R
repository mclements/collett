#' @rdname utilities
#' @title Utilities
#' @name step_s
#' @description Given a data-frame with an "s" step function, expand the data-frame
#' to include the steps.
#' @param data data-frame
#' @param x name of the x-variable (required)
#' @param y name of the y-variable (required)
#' @param ymin name of the ymin variable (optional)
#' @param ymax name of the ymax variable (optional)
#' @param group name of a grouping variable (optional)
#' @param add_origin logical for whether to add an origin to the start of each group
#' @param x_origin double for the value of x at the origin
#' @param y_origin double for the value of y, ymin and ymax at the origin
#' @return expanded data-frame with the same names
#' @examples
#'   step_s(data.frame(g=c(1,1), a=1:2, b=4:5), a, b)
#'   step_s(data.frame(g=c(2,2), a=3:4, b=6:7), a, b)
#'   step_s(data.frame(g=c(1,1,2,2), a=1:4, b=4:7), a, b, group=g)
step_s = function(data,x,y,ymin,ymax,group,add_origin=TRUE,x_origin=0,y_origin=1) {
    data = as.data.frame(data)
    .call = match.call()
    if (!missing(group)) {
        nm = deparse(substitute(group))
        newdata = by(data, data[[nm]], function(datai) {
            .call$data = datai
            .call$group=NULL
            eval(.call)
        })
        newdata = do.call(rbind, newdata)
        rownames(newdata) = NULL
        newdata
    } else {
        xn = deparse(substitute(x))
        yn = deparse(substitute(y))
        index = 1:nrow(data)
        if (add_origin) {
            xindex=c(1,rep(index,each=2))
            yindex=head(c(1,1,rep(index,each=2)),-1)
        } else {
            xindex=rep(index,each=2)
            yindex=head(rep(index,each=2),-1)
        }
        newdata = data[xindex,,drop=FALSE]
        newdata[[yn]] = data[[yn]][yindex]
        if (add_origin) {
            newdata[[xn]][1] = x_origin
            newdata[[yn]][1:2] = y_origin
        }
        if (!missing(ymin)) {
            nm = deparse(substitute(ymin))
            newdata[[nm]] = data[[nm]][yindex]
            if (add_origin)
                newdata[[nm]][1:2] = y_origin
        }        
        if (!missing(ymax)) {
            nm = deparse(substitute(ymax))
            newdata[[nm]] = data[[nm]][yindex]
            if (add_origin)
                newdata[[nm]][1:2] = y_origin
        }        
        rownames(newdata) = NULL
        newdata
    }
}

#' @rdname utilities
#' @name as.data.frame.survfit
#' @description Given a survfit object, return a data-frame
#' @param type which type of data-frame to return: either expanded (e.g. for plotting) or plain (not expanded)
#' @export
#' @examples
#'   sfit1 = survival::survfit(Surv(time,status)~rx, data=survival::colon,
#'                             subset=etype==1)
#'   with(as.data.frame(sfit1),
#'        tinyplot::plt(surv~time|strata,ymin=lower,ymax=upper,type="ribbon"))
as.data.frame.survfit = function(x, type=c("expanded","plain")) {
    type = match.arg(type)
    if ("strata" %in% names(x)) {
        df = with(x, data.frame(strata=rep(names(strata), strata),
                                time, surv, lower, upper))
        if (type=="plain") df else step_s(df, time, surv, lower, upper, group=strata)
    } else {
        df = with(x, data.frame(time, surv, lower, upper))
        if (type=="plain") df else step_s(df, time, surv, lower, upper)
    }
}

#' @rdname utilities
#' @name predict_coxph_tt
#' @title Calculate the linear predictor for the tt argument for a
#'     coxph fit
#' @description Calculates lp=tt(x). Typically, the tt function should
#'     include an intercept term (see the examples below). Note that
#'     spline terms assume that the x argument is multiplicative;
#'     moreover, the additional arguments are not passed. For other
#'     types of tt terms, the x is passed directly to the tt function
#'     together with other arguments.
#' @param object a coxph fit with one (and currently only one) tt
#'     argument
#' @param times a numeric vector of times to evaluate the linear
#'     predictor
#' @param type a character for the type of prediction (currently only
#'     the linear predictor for the tt argument)
#' @param se.fit a logical for whether to return the standard errors
#' @param x a numeric scalar to pass to the tt function (assumed to be
#'     multiplicative for any spline terms)
#' @param ... other parameters to pass to the tt function
#' @return a vector of fitted values (when se.fit=FALSE) or a data-frame
#'     with fitted and se.fit columns (when se.fit=TRUE)
#' @examples
#'  library(splines)
#'  library(tinyplot)
#'  fit1 = coxph(Surv(time,status)~tt(treat),data=breast_rfs,
#'               tt=function(x,t,...) x*cbind(1,t))
#'  fit2 = coxph(Surv(time,status)~tt(treat),data=breast_rfs,
#'               tt=function(x,t,...) x*ns(t,df=4,intercept=TRUE))
#'  times = seq(0,2500,len=301L)
#'  df1 = transform(predict_coxph_tt(fit1,times,se.fit=TRUE),
#'                  lower=exp(fitted-1.96*se.fit),
#'                  upper=exp(fitted+1.96*se.fit),
#'                  fitted=exp(fitted),
#'                  model="linear",times=times)
#'  df2 = transform(predict_coxph_tt(fit2,times,se.fit=TRUE),
#'                  lower=exp(fitted-1.96*se.fit),
#'                  upper=exp(fitted+1.96*se.fit),
#'                  fitted=exp(fitted),
#'                  model="ns",times=times)
#'  with(rbind(df1,df2),
#'       plt(fitted ~ times | model, ymin=lower, ymax=upper, type="ribbon",
#'           xlab="Time since diagnosis (days)",
#'           ylab="Hazard ratio comparing treated with untreated"))
#'  with(subset(breast_rfs,status==1), rug(time))
#' @export
predict_coxph_tt = function(object, times, type="lp", se.fit=FALSE, x=1, ...) {
    type = match.arg(type)
    tt_index = attr(object$terms,"specials")$tt
    stopifnot(inherits(object,"coxph"),
              is.integer(tt_index),
              length(tt_index)==1)
    tt_predvars = attr(object$terms,"predvars")[[tt_index+1]]
    if (tt_predvars[[1]] == as.name("tt")) {
        X = eval(object$call$tt)(x,times,...)
    } else {
        assign(as.character(tt_predvars[[2]]), times)
        X = x*eval(tt_predvars)
    }
    if (is.null(attr(X,"dim")))
        X = matrix(X,ncol=1)
    n = length(coef(object))
    index = (n-ncol(X)+1):n
    tt_coef = coef(object)[index]
    fitted = drop(X %*% tt_coef)
    if (!se.fit)
        return(fitted)
    ## check = sqrt(diag(X %*% vcov(object)[index,index] %*% t(X)))
    se.fit = sqrt(rowSums(X %*% vcov(object)[index,index] * X))
    data.frame(fitted,se.fit)
}
