// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <string>
#include <stdexcept>
#include <limits>
namespace reaction {
inline double parse_parameter(const std::string& raw,bool positive){
  std::size_t end=0;double value=std::stod(raw,&end);
  if(end!=raw.size()||value!=value||value>std::numeric_limits<double>::max()||value<0||(positive&&value==0))
    throw std::runtime_error(positive?"Finite positive parameter required.":"Finite nonnegative parameter required.");
  return value;
}
}
