cmake_minimum_required(VERSION 3.25)

# Stay in the tool until the first group is full. The caller times out on deadlock.
while(NOT EXISTS "${LOG}/ready")

endwhile()
