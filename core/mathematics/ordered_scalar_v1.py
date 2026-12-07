"""Bounded exact ordering of canonical rational-valued real source scalars.

Reuse the original scalar representation owner. No float conversion, model
evaluation, inferred constant value or process-global integer-limit change.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
from scalar_semantics_v1 import check_scalar, _integer_text


class OrderedScalarError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


class OrderedRealContext:
    """One bounded validation request; caches exact values, never source edits."""
    def __init__(self, *, maximum_values=4096, maximum_bits=8388608):
        if (type(maximum_values) is not int or not 1 <= maximum_values <= 4096 or
                type(maximum_bits) is not int or not 1 <= maximum_bits <= 8388608):
            raise OrderedScalarError("OrderBudget", "Exact ordering requires bounded original-owner limits")
        self.maximum_values = maximum_values
        self.remaining_bits = maximum_bits
        self._values = {}

    def _reserve(self, cost):
        if cost > self.remaining_bits:
            raise OrderedScalarError("OrderBudget", "Exact scalar ordering exceeds its retained arithmetic budget")
        self.remaining_bits -= cost

    def value(self, source):
        kind = check_scalar(source)["kind"]
        if kind not in ("integer", "rational", "decimal", "binary32", "binary64"):
            raise OrderedScalarError("OrderUnavailable", "This exact ordering profile cannot order symbolic or complex values")
        key = tuple(sorted(source.items()))
        if key in self._values:
            return self._values[key]
        if len(self._values) >= self.maximum_values:
            raise OrderedScalarError("OrderBudget", "Too many distinct exact scalar order operands")
        if kind == "integer":
            numerator = _integer_text(source["decimal"])
            self._reserve(abs(numerator).bit_length()+1)
            result = Fraction(numerator)
        elif kind == "rational":
            numerator = _integer_text(source["numerator"])
            denominator = _integer_text(source["denominator"],positive=True)
            self._reserve(abs(numerator).bit_length()+denominator.bit_length()+1)
            result = Fraction(numerator,denominator)
        elif kind == "decimal":
            coefficient = _integer_text(source["coefficient"])
            exponent = source["exponent"]
            # Reserve a conservative bit bound BEFORE creating the power of10.
            self._reserve(abs(coefficient).bit_length()+4*abs(exponent)+2)
            result = Fraction(coefficient*10**exponent) if exponent >= 0 else Fraction(coefficient,10**(-exponent))
        else:
            fraction_bits,exponent_bits,bias = (23,8,127) if kind=="binary32" else (52,11,1023)
            bits = int(source["bits"],16)
            negative = bits >> (fraction_bits+exponent_bits)
            exponent = (bits >> fraction_bits) & ((1<<exponent_bits)-1)
            significand = bits & ((1<<fraction_bits)-1)
            power = 1-bias-fraction_bits
            if exponent:
                significand += 1<<fraction_bits
                power = exponent-bias-fraction_bits
            if negative: significand = -significand
            self._reserve(abs(significand).bit_length()+abs(power)+2)
            result = Fraction(significand*(1<<power)) if power>=0 else Fraction(significand,1<<(-power))
        self._values[key] = result
        return result

    def compare(self, left, right):
        left,right = self.value(left),self.value(right)
        return (left>right)-(left<right)

    def receipt(self):
        return {"schema":"gxtxt.math.ordered-real-receipt.v1", "arithmetic":"exact_rational",
                "distinct_values":len(self._values), "remaining_retained_bits":self.remaining_bits,
                "source_representations_preserved":True, "model_evaluation_performed":False,
                "mathematical_admission":False}


class BoundedRealArithmetic:
    """Reserve conservative derived numerator/denominator bits BEFORE work.

    Cumulative reservations bound all intermediates and retained cell/memo
    ranges, even when canonical Fraction reduction makes a result smaller.
    Source literals retain the separate original OrderedRealContext budget.
    """
    def __init__(self, *, maximum_result_bits=1048576, maximum_total_bits=8388608):
        if (type(maximum_result_bits) is not int or not 2 <= maximum_result_bits <= 1048576
                or type(maximum_total_bits) is not int or not 2 <= maximum_total_bits <= 8388608):
            raise OrderedScalarError("DerivedArithmeticBudget", "Derived exact arithmetic requires bounded limits")
        self.maximum_result_bits = maximum_result_bits
        self.maximum_total_bits = maximum_total_bits
        self.remaining_bits = maximum_total_bits
        self.operations = 0

    @staticmethod
    def _parts(value):
        if type(value) is not Fraction:
            raise OrderedScalarError("DerivedArithmeticType", "Exact range arithmetic requires canonical rational operands")
        return abs(value.numerator).bit_length(),value.denominator.bit_length()

    def operation(self, name, left, right=None):
        ln,ld = self._parts(left)
        if name=="negative": estimate=ln+ld+1
        elif name=="power":
            if type(right) is not int or not -16 <= right <= 16:
                raise OrderedScalarError("DerivedArithmeticType", "Exact range power requires a bounded integer exponent")
            if right<0 and left==0:
                raise OrderedScalarError("DerivedArithmeticDomain", "A negative power requires a nonzero exact operand")
            estimate=(ln+ld)*abs(right)+2
        else:
            rn,rd = self._parts(right)
            if name=="add":estimate=max(ln+rd,rn+ld)+ld+rd+2
            elif name in ("multiply","divide"):estimate=ln+ld+rn+rd+2
            else:raise OrderedScalarError("DerivedArithmeticType", "Unknown exact range arithmetic operation")
            if name=="divide" and right==0:
                raise OrderedScalarError("DerivedArithmeticDomain", "Exact range division requires a nonzero operand")
        if estimate>self.maximum_result_bits or estimate>self.remaining_bits:
            raise OrderedScalarError("DerivedArithmeticBudget", "Derived exact range exceeds its reserved arithmetic-bit budget")
        self.remaining_bits-=estimate;self.operations+=1
        if name=="negative":result=-left
        elif name=="power":result=left**right
        elif name=="add":result=left+right
        elif name=="multiply":result=left*right
        else:result=left/right
        numerator,denominator=self._parts(result)
        if numerator+denominator>estimate:
            raise OrderedScalarError("DerivedArithmeticBound", "Exact result exceeded its conservative preflight bound")
        return result

    def receipt(self):
        return {"schema":"gxtxt.math.derived-real-budget.v1", "maximum_result_bits":self.maximum_result_bits,
                "maximum_total_bits":self.maximum_total_bits,"remaining_reserved_bits":self.remaining_bits,
                "derived_operations":self.operations,"reservation_before_construction":True,
                "mathematical_admission":False}
