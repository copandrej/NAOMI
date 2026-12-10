# Same image as the Ray cluster, so Ray and Python versions always match the Ray client
FROM copandrej/ijs-custom:ray-amd64-ray261-ml

USER root
WORKDIR /root
ENV PYTHONPATH=/root

# Copy the actual code
COPY . /root

# This tag is supplied by the build script and will be used to determine the version
# when registering tasks, workflows, and launch plans
ARG tag
ENV FLYTE_INTERNAL_IMAGE=$tag
