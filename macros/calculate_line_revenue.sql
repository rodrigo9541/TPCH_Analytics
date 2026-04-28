{% macro calculate_line_revenue(extended_price, discount_percentage) %}
    ({{ extended_price }} * (1 - {{ discount_percentage }}))
{% endmacro %}
